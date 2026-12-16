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

OLD = "preview@sha256:" + "0" * 64
PUSH = "flux push artifact oci://ghcr.io/raghav19/gpu-inference/vllm:preview --path=apps/vllm --source=x --revision=y"


def revision(digit: str) -> str:
    """Return the Flux revision of the pushed digest that has 64 times this digit."""
    return "preview@sha256:" + digit * 64


def cluster(tmp: str, applied: str, ready: str) -> Path:
    """Write the Kustomization state that the fake kubectl reads: the applied revision and Ready."""
    path = Path(tmp)
    (path / "revision").write_text(applied)
    (path / "ready").write_text(ready)
    (path / "log").touch()
    return path


def start(state: Path, event: str, command: str, digit: str = "1", output: str = "") -> subprocess.Popen:
    """Start the hook with one hook input. The push output has the digest of 64 times digit."""
    env = {**os.environ, "PATH": f"{fake}:{os.environ['PATH']}", "TMPDIR": str(state), "FAKE_CLUSTER": str(state)}
    # The log lines of `flux push artifact`. The Bash tool returns stdout and stderr.
    if not output:
        output = f"► pushing artifact to ghcr.io/raghav19/gpu-inference/vllm:preview\n✔ artifact successfully pushed to ghcr.io/raghav19/gpu-inference/vllm@sha256:{digit * 64}\n"
    hook_input = {
        "hook_event_name": event,
        "tool_name": "Bash",
        "tool_input": {"command": command},
        "tool_response": {"stdout": "", "stderr": output, "interrupted": False, "isImage": False},
    }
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


def push(state: Path, command: str = PUSH, digit: str = "1", output: str = "") -> tuple[int, str, str]:
    """Run the PostToolUse hook after a push."""
    return finish(start(state, "PostToolUse", command, digit, output))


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

    # Step 1: the pushed revision is applied and Ready: exit 0 with no output.
    with tempfile.TemporaryDirectory() as tmp:
        expect("Ready", push(cluster(tmp, revision("1"), "True")), (0, "", ""))

    # Step 2: the pushed revision is not Ready: exit 2, the Flux message and the events.
    with tempfile.TemporaryDirectory() as tmp:
        code, stdout, stderr = push(cluster(tmp, revision("1"), "False"))
        expect("not Ready: exit code", code, 2)
        expect("not Ready: stdout", stdout, "")
        expect("not Ready: Flux message", "kustomize build failed: map[string]" in stderr, True)
        expect("not Ready: events", "ReconciliationFailed" in stderr, True)

    # Step 3: the older revision is Ready. The hook waits for the pushed revision.
    with tempfile.TemporaryDirectory() as tmp:
        state = cluster(tmp, OLD, "True")
        proc = start(state, "PostToolUse", PUSH)
        time.sleep(1)
        expect("older revision Ready: the hook still waits", proc.poll(), None)
        (state / "revision").write_text(revision("1"))
        expect("pushed revision Ready", finish(proc), (0, "", ""))

    # Step 4: Flux never applies the pushed revision: red after the timeout of the wait.
    with tempfile.TemporaryDirectory() as tmp:
        expect("revision not applied: exit code", push(cluster(tmp, OLD, "True"))[0], 2)

    # Step 5: a push output with no digest: exit 2 with the cause, no red result.
    with tempfile.TemporaryDirectory() as tmp:
        state = cluster(tmp, OLD, "True")
        code, _, stderr = push(state, output="error: no output")
        expect("no digest: exit code", code, 2)
        expect("no digest: message", "digest" in stderr, True)
        push(state, output="error: no output")
        push(state, output="error: no output")
        expect("no digest: no red result", before_push(state)[0], "allow")

    # Step 6: another command does nothing, also after 3 red results.
    with tempfile.TemporaryDirectory() as tmp:
        state = cluster(tmp, revision("1"), "False")
        for _ in range(3):
            push(state)
        expect("other command after the push", push(state, "flux get all -A"), (0, "", ""))
        expect("other command before the push", before_push(state, "kubectl get pods")[0], "allow")

    # Step 7: a second push stops the first wait. The first hook exits 0, no count.
    with tempfile.TemporaryDirectory() as tmp:
        state = cluster(tmp, OLD, "True")
        first = start(state, "PostToolUse", PUSH, "1")
        for _ in range(100):
            if "wait" in (state / "log").read_text():
                break
            time.sleep(0.1)
        (state / "revision").write_text(revision("2"))
        expect("second push", push(state, digit="2"), (0, "", ""))
        expect("first push after the second push", finish(first), (0, "", ""))
        expect("the second push stopped the first kubectl", "stopped" in (state / "log").read_text(), True)

    # Step 8: the third red result in a row denies the next push.
    # When the user deletes the state file, the push can continue.
    with tempfile.TemporaryDirectory() as tmp:
        state = cluster(tmp, revision("1"), "False")
        push(state)
        push(state)
        expect("2 red results", before_push(state)[0], "allow")
        push(state)
        decision, reason = before_push(state)
        expect("3 red results", decision, "deny")
        red_file = state / "flux-health" / "red-count"
        expect("deny reason names the state file", str(red_file) in reason, True)
        red_file.unlink()
        expect("state file deleted", before_push(state)[0], "allow")

    # Step 9: a green result resets the count.
    with tempfile.TemporaryDirectory() as tmp:
        state = cluster(tmp, revision("1"), "False")
        for ready in ["False", "False", "True", "False", "False"]:
            (state / "ready").write_text(ready)
            push(state)
        expect("red, red, green, red, red", before_push(state)[0], "allow")

    # Print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
