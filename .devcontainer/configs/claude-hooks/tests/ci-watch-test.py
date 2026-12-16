#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests ci-watch.sh against a fake check-runs API. prek runs it when the hook changes."""

import json
import os
import subprocess
import sys
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import ClassVar

hook = Path(__file__).parent.parent / "ci-watch.sh"


def runs(*conclusions: str | None) -> dict:
    """Return the check runs of a commit. None is a check run that is not complete."""
    checks = [
        {"id": 100 + i, "name": f"check{i}", "status": "completed" if c else "in_progress", "conclusion": c}
        for i, c in enumerate(conclusions)
    ]
    return {"total_count": len(checks), "check_runs": checks}


class Api(BaseHTTPRequestHandler):
    """A fake check-runs API. It gives the answers in order, then repeats the last one."""

    answers: ClassVar[list[dict]] = []

    def do_GET(self) -> None:
        body = self.answers.pop(0) if len(self.answers) > 1 else self.answers[0]
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(body).encode())

    def log_message(self, format: str, *args: object) -> None:
        """Keep the test output clean."""


def main() -> int:
    """Run each case. Print each failure. Return 1 when a case fails."""
    server = ThreadingHTTPServer(("127.0.0.1", 0), Api)
    threading.Thread(target=server.serve_forever, daemon=True).start()

    # A commit in a worktree sets GIT_DIR. With it, each git call changes the real clone.
    for key in [k for k in os.environ if k.startswith("GIT_")]:
        del os.environ[key]
    api = f"http://127.0.0.1:{server.server_port}"
    env = os.environ | {
        "GITHUB_API_URL": api,
        "GITHUB_REPOSITORY": "acme/demo",
        "GH_TOKEN": "test",
        "CI_WATCH_INTERVAL": "0.05",
        "NO_PROXY": "127.0.0.1",
    }
    repo = Path(tempfile.mkdtemp()) / "repo"
    for args in (
        ["init", "-q", str(repo)],
        ["-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "c"],
    ):
        subprocess.run(["git", *args], check=True, env=env)
    push = json.dumps({"cwd": str(repo), "tool_name": "Bash", "tool_input": {"command": "git push"}})
    failures = []

    def case(name: str, want: int | None, answers: list[dict], says: str = "") -> None:
        """Run the hook with the API answers. Check the exit code and stderr. None: the hook still waits after 2 s."""
        Api.answers = answers
        try:
            result = subprocess.run([str(hook)], input=push, capture_output=True, text=True, env=env, timeout=2, check=False)
            got, err = result.returncode, result.stderr
        except subprocess.TimeoutExpired:
            got, err = None, ""
        if got != want or says not in err or (want == 0 and err):
            failures.append(f"FAIL {name}: want exit {want}, got {got}\n{err}")

    # Red wakes Claude with the name of the failed check.
    case("red", 2, [runs("success", "failure")], says="check1")
    # Green prints nothing.
    case("green", 0, [runs("success", "skipped")])
    # The hook waits: no check run yet, then a check run that runs, then the result.
    case("wait", 2, [runs(), runs(None), runs("failure")], says="check0")
    # A check that still runs is not a failure.
    case("wait for green", 0, [runs(None), runs("success")])
    # No PR, so no check run: the hook waits until Claude Code stops it at the timeout.
    case("no checks", None, [runs()])

    server.shutdown()
    print("\n".join(failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
