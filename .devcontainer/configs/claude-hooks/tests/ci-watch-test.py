#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests ci-watch.sh against a fake GitHub API, one case for each path of the #728 flow. prek runs it when the hook changes."""

import json
import os
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import ClassVar

hook = Path(__file__).parent.parent / "ci-watch.sh"

LOG = """\
2026-12-15T15:13:31.0000000Z ##[group]Run prek
2026-12-15T15:13:31.0000000Z prek run --from-ref "$BASE"
2026-12-15T15:13:31.0000000Z ##[endgroup]
2026-12-15T15:13:31.0000000Z yamlfmt.....Failed
2026-12-15T15:13:31.0000000Z - files were modified by this hook
2026-12-15T15:13:31.0000000Z ##[error]Process completed with exit code 1.
2026-12-15T15:13:31.0000000Z Post job cleanup.
2026-12-15T15:13:31.0000000Z Cleaning up orphan processes
"""


def pr(sha: str) -> list[dict]:
    """Return the open PR list of the branch, with one PR."""
    return [{"number": 7, "head": {"sha": sha}}]


def runs(*conclusions: str | None) -> dict:
    """Return the check runs of a commit. None is a check run that is not complete."""
    return {
        "total_count": len(conclusions),
        "check_runs": [
            {
                "id": 100 + i,
                "name": f"check{i}",
                "html_url": f"https://example.test/job/{100 + i}",
                "status": "in_progress" if c is None else "completed",
                "conclusion": c,
            }
            for i, c in enumerate(conclusions)
        ],
    }


class Api(BaseHTTPRequestHandler):
    """A fake GitHub API. Each route gives its answers in order, then repeats the last one."""

    routes: ClassVar[dict[str, list]] = {}

    def do_GET(self) -> None:
        if "/logs" in self.path:
            # The real API sends a redirect to the log host.
            self.send_response(302)
            self.send_header("Location", "/blob/job-logs.txt")
            self.end_headers()
            return
        key = "log" if self.path.startswith("/blob/") else "pulls" if "/pulls?" in self.path else "runs"
        answers = self.routes[key]
        body = answers.pop(0) if len(answers) > 1 else answers[0]
        data = (body if isinstance(body, str) else json.dumps(body)).encode()
        self.send_response(200)
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, format: str, *args: object) -> None:
        """Keep the test output clean."""


def git(repo: Path, *args: str) -> str:
    """Run git in the repo and return its output."""
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, check=True).stdout.strip()


def main() -> int:
    """Run each case. Print each failure. Return 1 when a case fails."""
    server = ThreadingHTTPServer(("127.0.0.1", 0), Api)
    threading.Thread(target=server.serve_forever, daemon=True).start()

    # A commit in a worktree sets GIT_DIR. With it, each git call changes the real clone.
    for key in [k for k in os.environ if k.startswith("GIT_")]:
        del os.environ[key]
    env = dict(os.environ)
    env |= {
        "GITHUB_API_URL": f"http://127.0.0.1:{server.server_port}",
        "GH_TOKEN": "test",
        "CI_WATCH_INTERVAL": "0.05",
        "NO_PROXY": "127.0.0.1",
        "no_proxy": "127.0.0.1",
    }
    tmp = Path(tempfile.mkdtemp())
    repo = tmp / "repo"
    subprocess.run(["git", "init", "-q", "-b", "feat/x", str(repo)], check=True, env=env)
    git(repo, "remote", "add", "origin", "https://github.com/acme/demo.git")
    git(repo, "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "c")
    sha = git(repo, "rev-parse", "HEAD")
    red = repo / ".git" / "ci-red-feat-x"
    push = {"cwd": str(repo), "tool_name": "Bash", "tool_input": {"command": "git push"}}
    failures = []

    def case(name: str, want: int, routes: dict, stdin: dict = push, says: str = "", lacks: str = "") -> None:
        """Run the hook with the API answers. Check the exit code and the text on stderr."""
        Api.routes = {"log": [LOG], **routes}
        result = subprocess.run([str(hook)], input=json.dumps(stdin), capture_output=True, text=True, env=env, timeout=20, check=False)
        if result.returncode != want or says not in result.stderr or (lacks and lacks in result.stderr):
            failures.append(f"FAIL {name}: want exit {want}, got {result.returncode}\n{result.stderr}")
        if want == 0 and result.stderr:
            failures.append(f"FAIL {name}: want no output, got\n{result.stderr}")

    # Red: wake Claude with the step output, not the runner cleanup. The counter counts it.
    case("red", 2, {"pulls": [pr(sha)], "runs": [runs("success", "failure")]}, says="files were modified", lacks="orphan")
    case("red again", 2, {"pulls": [pr(sha)], "runs": [runs("failure")]}, says="## check0")
    if not red.exists() or len(red.read_text().splitlines()) != 2:
        failures.append("FAIL counter: want 2 red lines after 2 red results")

    # Green: no output, and the counter goes back to 0.
    case("green", 0, {"pulls": [pr(sha)], "runs": [runs("success", "skipped")]})
    if red.exists():
        failures.append("FAIL counter: a green result must delete the counter file")

    # The hook waits: first no check run, then a check run that runs, then the result.
    case("wait", 2, {"pulls": [pr(sha)], "runs": [runs(), runs(None), runs("failure")]}, says="CI failed on PR #7")

    # No open PR: the branch has no PR, or the PR merged before the push.
    case("no open PR", 0, {"pulls": [[]], "runs": [runs("failure")]})

    # The PR merges during the wait.
    case("merged in wait", 0, {"pulls": [pr(sha), []], "runs": [runs(None)]})

    # A newer push: the PR head is another commit.
    case("old commit", 0, {"pulls": [pr("f" * 40)], "runs": [runs("failure")]})

    # The create PR tool: the hook takes the commit from the PR head.
    create = {"cwd": str(repo), "tool_name": "mcp__github__create_pull_request", "tool_input": {"head": "feat/x"}}
    case("create PR", 2, {"pulls": [pr(sha)], "runs": [runs("failure")]}, stdin=create, says="CI failed")

    # The session closes: the parent shell stops, and the hook must stop with it.
    Api.routes = {"log": [LOG], "pulls": [pr(sha)], "runs": [runs(None)]}
    (tmp / "in.json").write_text(json.dumps(push))
    out = tmp / "out.txt"
    script = f'"{hook}" <"{tmp}/in.json" >"{out}" 2>&1 & echo $!'
    pid = int(subprocess.run(["bash", "-c", script], capture_output=True, text=True, env=env, check=True).stdout)
    deadline = time.monotonic() + 5
    while Path(f"/proc/{pid}").exists() and time.monotonic() < deadline:
        time.sleep(0.05)
    if Path(f"/proc/{pid}").exists() or out.read_text():
        failures.append("FAIL session closed: the hook must stop with no output when its parent stops")

    server.shutdown()
    print("\n".join(failures))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
