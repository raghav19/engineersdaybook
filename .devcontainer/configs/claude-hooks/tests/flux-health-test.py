#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests flux-health.sh with a fake kubectl on PATH. prek runs it when the hook or this test changes."""

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

hook = Path(__file__).parent.parent / "flux-health.sh"
fake = Path(__file__).parent / "fake-kubectl"

PUSH = "flux push artifact oci://ghcr.io/raghav19/gpu-inference/vllm:preview --path=apps/vllm --source=x --revision=y"


def start(state: Path, event: str, command: str, wait: str = "ready") -> subprocess.Popen:
    """Start the hook with one hook input. wait sets the result of the fake `kubectl wait`."""
    env = {**os.environ, "PATH": f"{fake}:{os.environ['PATH']}", "TMPDIR": str(state), "FAKE_WAIT": wait}
    hook_input = {"hook_event_name": event, "tool_name": "Bash", "tool_input": {"command": command}}
    proc = subprocess.Popen([str(hook)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)
    assert proc.stdin is not None
    proc.stdin.write(json.dumps(hook_input))
    proc.stdin.close()
    return proc


def finish(proc: subprocess.Popen) -> tuple[int, str, str]:
    """Wait for the hook. Return the exit code, stdout and stderr."""
    try:
        stdout, stderr = proc.communicate(timeout=15)
    except subprocess.TimeoutExpired:
        proc.kill()
        return -1, "", "the hook did not stop in 15 seconds"
    return proc.returncode, stdout, stderr


def push(state: Path, wait: str, command: str = PUSH) -> tuple[int, str, str]:
    """Run the PostToolUse hook after a push."""
    return finish(start(state, "PostToolUse", command, wait))


def before_push(state: Path, command: str = PUSH) -> tuple[str, str]:
    """Run the PreToolUse hook before a push. Return deny or allow, and the reason."""
    code, stdout, _ = finish(start(state, "PreToolUse", command))
    if code != 0 or not stdout:
        return "allow", ""
    output = json.loads(stdout)["hookSpecificOutput"]
    return output["permissionDecision"], output["permissionDecisionReason"]


def main() -> None:
    failed = []

    def expect(case: str, got: object, want: object) -> None:
        if got != want:
            failed.append(f"{case}: want {want!r}, got {got!r}")

    # Step 1: a Ready result exits 0 with no output.
    with tempfile.TemporaryDirectory() as tmp:
        expect("Ready", push(Path(tmp), "ready"), (0, "", ""))

    # Step 2: a not-Ready result exits 2 and prints the Flux message and the events.
    with tempfile.TemporaryDirectory() as tmp:
        code, stdout, stderr = push(Path(tmp), "red")
        expect("not Ready: exit code", code, 2)
        expect("not Ready: stdout", stdout, "")
        expect("not Ready: Flux message", "kustomize build failed: map[string]" in stderr, True)
        expect("not Ready: events", "ReconciliationFailed" in stderr, True)

    # Step 3: another command does nothing, also after 3 red results.
    with tempfile.TemporaryDirectory() as tmp:
        for _ in range(3):
            push(Path(tmp), "red")
        expect("other command after the push", push(Path(tmp), "red", "flux get all -A"), (0, "", ""))
        expect("other command before the push", before_push(Path(tmp), "kubectl get pods")[0], "allow")

    # Step 4: a second push stops the first wait. The first hook exits 0 and counts nothing.
    with tempfile.TemporaryDirectory() as tmp:
        first = start(Path(tmp), "PostToolUse", PUSH, "block")
        pid_file = Path(tmp) / "flux-health" / "wait.pid"
        for _ in range(100):
            if pid_file.exists() and pid_file.read_text().strip():
                break
            time.sleep(0.1)
        expect("second push", push(Path(tmp), "ready"), (0, "", ""))
        expect("first push after the second push", finish(first), (0, "", ""))

    # Step 5: the third red result in a row denies the next push.
    # When the user deletes the state file, the push can continue.
    with tempfile.TemporaryDirectory() as tmp:
        push(Path(tmp), "red")
        push(Path(tmp), "red")
        expect("2 red results", before_push(Path(tmp))[0], "allow")
        push(Path(tmp), "red")
        decision, reason = before_push(Path(tmp))
        expect("3 red results", decision, "deny")
        red_file = Path(tmp) / "flux-health" / "red-count"
        expect("deny reason names the state file", str(red_file) in reason, True)
        red_file.unlink()
        expect("state file deleted", before_push(Path(tmp))[0], "allow")

    # Step 6: a green result resets the count.
    with tempfile.TemporaryDirectory() as tmp:
        for wait in ["red", "red", "ready", "red", "red"]:
            push(Path(tmp), wait)
        expect("red, red, green, red, red", before_push(Path(tmp))[0], "allow")

    # Print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
