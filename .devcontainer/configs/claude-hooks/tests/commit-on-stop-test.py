#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pytest==9.2.0"]
# ///
"""Tests the round limit and the commit of commit-on-stop.py. prek runs it when the hook changes."""

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python

HOOK = Path(__file__).resolve().parent.parent / "commit-on-stop.py"
# A fake pre-commit hook takes the place of prek. It exits with the code in COMMIT_EXIT.
# It is a file in the repo, because the sandbox mounts /tmp noexec.
FAKE_GIT_HOOKS = Path(__file__).resolve().parent / "commit-on-stop-git-hooks"
MESSAGE = "chore: save the work of the agent at the end of the turn"


@pytest.fixture(autouse=True)
def git_env(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    """Sets the environment of the hook and of git for each test. monkeypatch puts it back after the test."""
    # A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
    local_vars = subprocess.run(["git", "rev-parse", "--local-env-vars"], check=True, capture_output=True, text=True).stdout.split()
    for name in local_vars:
        monkeypatch.delenv(name, raising=False)
    for name, value in {
        "GIT_CONFIG_COUNT": "1",
        "GIT_CONFIG_KEY_0": "core.hooksPath",
        "GIT_CONFIG_VALUE_0": str(FAKE_GIT_HOOKS),
        "GIT_AUTHOR_NAME": "test",
        "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "test",
        "GIT_COMMITTER_EMAIL": "test@example.com",
        "TMPDIR": str(tmp_path),
    }.items():
        monkeypatch.setenv(name, value)


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    """A repo with one uncommitted file."""
    repo = tmp_path / "repo"
    subprocess.run(["git", "init", "-q", str(repo)], check=True)
    (repo / "file.txt").write_text("change\n")
    return repo


def stop(repo: Path, *, active: bool, commit_exit: int) -> subprocess.CompletedProcess[str]:
    """Runs the hook once, as Claude Code does at a stop."""
    payload = json.dumps({"session_id": "s1", "cwd": str(repo), "stop_hook_active": active})
    env = os.environ | {"COMMIT_EXIT": str(commit_exit)}
    return subprocess.run([str(HOOK)], input=payload, check=False, capture_output=True, text=True, env=env)


def commits(repo: Path) -> list[str]:
    """Returns the message of each commit in the test repo."""
    return subprocess.run(["git", "-C", str(repo), "log", "--format=%s"], check=False, capture_output=True, text=True).stdout.splitlines()


def test_blocks_3_rounds_then_tells_the_user(repo: Path) -> None:
    """Each commit fails: the hook blocks 3 stops, then lets Claude stop with a systemMessage."""
    # commit_exit=1 makes the fake pre-commit fail.
    for active in (False, True, True):  # stops 1 to 3: each blocks with exit 2
        assert stop(repo, active=active, commit_exit=1).returncode == 2
    last = stop(repo, active=True, commit_exit=1)  # stop 4: count 4 is over the limit
    assert last.returncode == 0  # Claude stops
    assert "systemMessage" in last.stdout  # the user sees the failure
    assert commits(repo) == []  # no commit


def test_active_false_resets_the_count(repo: Path) -> None:
    """A stop with active=False resets the count, so the hook blocks again after 3 failed stops."""
    for active in (False, True, True):  # stops 1 to 3 fail: count 3
        stop(repo, active=active, commit_exit=1)
    # Stop 4 has active=False, so the hook deletes the round file.
    # This failure then writes 1 line. Count 1 is below the limit, so exit 2.
    assert stop(repo, active=False, commit_exit=1).returncode == 2


def test_commits_when_the_commit_passes(repo: Path) -> None:
    """The commit passes: the hook commits the change and lets Claude stop."""
    # commit_exit=0 makes the fake pre-commit pass.
    assert stop(repo, active=False, commit_exit=0).returncode == 0
    assert commits(repo) == [MESSAGE]  # git log shows the commit of the hook


def test_no_empty_commit(repo: Path) -> None:
    """A clean repo lets Claude stop, and the hook adds no commit."""
    stop(repo, active=False, commit_exit=0)  # stop 1 commits file.txt
    assert stop(repo, active=False, commit_exit=0).returncode == 0  # stop 2: git status is clean
    assert commits(repo) == [MESSAGE]  # still 1 commit


if __name__ == "__main__":
    # No .pytest_cache: the Stop hook commits each untracked file.
    sys.exit(pytest.main([__file__, "-q", "--tb=short", "-p", "no:cacheprovider"]))
