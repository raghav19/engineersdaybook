#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests the commit and the retry limit of commit-on-stop.py. prek runs it when the hook changes."""

import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

here = Path(__file__).resolve().parent.parent
hook = here / "commit-on-stop.py"
tmp = Path(tempfile.mkdtemp())

PREK_TOML = """\
default_stages = ["pre-commit"]
[[repos]]
repo = "builtin"
hooks = [
  { id = "end-of-file-fixer" },
  { id = "no-commit-to-branch", args = ["--branch", "main"] },
]
[[repos]]
repo = "local"
[[repos.hooks]]
id = "exit-code"
name = "exit code"
language = "system"
entry = "sh -c 'exit $(cat ../prek-exit)'"
pass_filenames = false
always_run = true
"""

# A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
# Docs: https://git-scm.com/docs/githooks
local_vars = subprocess.run(["git", "rev-parse", "--local-env-vars"], check=False, capture_output=True, text=True).stdout.split()
env = {k: v for k, v in os.environ.items() if k not in local_vars}
# A caller (prek run with SKIP=no-commit-to-branch) can skip the main check of the test commits.
for name in ("PLUGIN_UNIX_SOCKET_DIR", "SKIP", "PREK_SKIP"):
    env.pop(name, None)
# A commit runs prek through the git hooks of this repo, in the sandbox and in CI.
env |= {
    "GIT_CONFIG_COUNT": "1",
    "GIT_CONFIG_KEY_0": "core.hooksPath",
    "GIT_CONFIG_VALUE_0": str(here.parent / "git-hooks"),
    "GIT_AUTHOR_NAME": "test",
    "GIT_AUTHOR_EMAIL": "test@example.com",
    "GIT_COMMITTER_NAME": "test",
    "GIT_COMMITTER_EMAIL": "test@example.com",
    "TMPDIR": str(tmp),
}

# Two repos: "repo" on a feature branch and "main" on main.
# Its hook exit-code exits with the code in the file prek-exit, next to the repos.
for branch in ("repo", "main"):
    subprocess.run(["git", "init", "-q", "-b", branch, str(tmp / branch)], check=True, env=env)
    (tmp / branch / "prek.toml").write_text(PREK_TOML)

failures: list[str] = []


def stop(active: bool, prek_exit: int, repo: str = "repo") -> subprocess.CompletedProcess[str]:
    """Runs the hook once, as Claude Code does at a stop."""
    (tmp / "prek-exit").write_text(str(prek_exit))
    payload = json.dumps({"session_id": "s1", "cwd": str(tmp / repo), "stop_hook_active": active})
    return subprocess.run([str(hook)], input=payload, check=False, capture_output=True, text=True, env=env)


def want(what: str, ok: bool) -> None:
    """Records a failure when ok is false."""
    if not ok:
        failures.append(what)


def git(*args: str, repo: str = "repo") -> str:
    """Runs git in a test repo and returns its output."""
    return subprocess.run(["git", "-C", str(tmp / repo), *args], check=False, capture_output=True, text=True, env=env).stdout.strip()


def commits() -> int:
    """Counts the commits in the feature repo."""
    return int(git("rev-list", "--count", "--all") or 0)


# prek fails each time: the hook blocks 3 times, then lets Claude stop and tells the user.
for i, active in enumerate([False, True, True], start=1):
    r = stop(active, 1)
    want(f"round {i}: exit 2, got {r.returncode}: {r.stderr}", r.returncode == 2)
r = stop(True, 1)
want(f"round 4: exit 0, got {r.returncode}", r.returncode == 0)
want("round 4: systemMessage", "systemMessage" in r.stdout)
want("no commit after 4 failed rounds", commits() == 0)

# A new message from the user starts the count again.
want("new message: exit 2", stop(False, 1).returncode == 2)

# prek passes: the hook commits all changes with the fixed message.
want("pass: exit 0", stop(True, 0).returncode == 0)
want("pass: one commit", commits() == 1)
want("pass: clean tree", git("status", "--porcelain") == "")
want("pass: fixed message", git("log", "-1", "--format=%s") == "chore: save the work of the agent at the end of the turn")

# No changes: no commit.
want("no changes: exit 0", stop(False, 0).returncode == 0)
want("no changes: no empty commit", commits() == 1)

# A fixer changes a file and fails the commit. At the next stop, the commit gets the fix.
(tmp / "repo" / "fix.txt").write_text("no newline")
want("fixer: exit 2", stop(False, 0).returncode == 2)
want("fixer: exit 0 at the next stop", stop(True, 0).returncode == 0)
want("fixer: one more commit", commits() == 2)

# On main, prek stops the commit.
want("main: exit 2", stop(False, 0, "main").returncode == 2)
want("main: no commit", git("rev-list", "--all", repo="main") == "")

subprocess.run(["rm", "-rf", str(tmp)], check=False)
for failure in failures:
    print(f"FAIL: {failure}")
sys.exit(1 if failures else 0)
