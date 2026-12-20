#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pytest==9.2.0"]
# ///
"""Tests the commit and the round limit of commit-on-stop.py. prek runs it when the hook changes."""

import json
import subprocess
import sys
from pathlib import Path

import pytest  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python

HOOK = Path(__file__).resolve().parent.parent / "commit-on-stop.py"
GIT_HOOKS = HOOK.parent.parent / "git-hooks"
MESSAGE = "chore: save the work of the agent at the end of the turn"

# The test repo gets 2 real prek hooks and 1 hook that exits with the code in ../prek-exit.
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


@pytest.fixture(autouse=True)
def git_env(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    """Sets the environment of the hook and of git for each test. monkeypatch puts it back after the test."""
    # A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
    local_vars = subprocess.run(["git", "rev-parse", "--local-env-vars"], check=True, capture_output=True, text=True).stdout.split()
    # A caller (prek run with SKIP=no-commit-to-branch) can skip the main check of the test commits.
    for name in [*local_vars, "PLUGIN_UNIX_SOCKET_DIR", "SKIP", "PREK_SKIP"]:
        monkeypatch.delenv(name, raising=False)
    # A commit runs prek through the git hooks of this repo, in the sandbox and in CI.
    for name, value in {
        "GIT_CONFIG_COUNT": "1",
        "GIT_CONFIG_KEY_0": "core.hooksPath",
        "GIT_CONFIG_VALUE_0": str(GIT_HOOKS),
        "GIT_AUTHOR_NAME": "test",
        "GIT_AUTHOR_EMAIL": "test@example.com",
        "GIT_COMMITTER_NAME": "test",
        "GIT_COMMITTER_EMAIL": "test@example.com",
        "TMPDIR": str(tmp_path),
    }.items():
        monkeypatch.setenv(name, value)


def make_repo(tmp_path: Path, branch: str) -> Path:
    """Makes a repo with an uncommitted prek.toml."""
    repo = tmp_path / branch
    subprocess.run(["git", "init", "-q", "-b", branch, str(repo)], check=True)
    (repo / "prek.toml").write_text(PREK_TOML)
    return repo


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    """A repo on a feature branch."""
    return make_repo(tmp_path, "feature")


def stop(repo: Path, *, active: bool, prek_exit: int) -> subprocess.CompletedProcess[str]:
    """Runs the hook once, as Claude Code does at a stop."""
    (repo.parent / "prek-exit").write_text(str(prek_exit))
    payload = json.dumps({"session_id": "s1", "cwd": str(repo), "stop_hook_active": active})
    return subprocess.run([str(HOOK)], input=payload, check=False, capture_output=True, text=True)


def git(repo: Path, *args: str) -> str:
    """Runs git in a test repo and returns its output."""
    return subprocess.run(["git", "-C", str(repo), *args], check=False, capture_output=True, text=True).stdout.strip()


def commits(repo: Path) -> int:
    """Counts the commits in a test repo."""
    return int(git(repo, "rev-list", "--count", "--all") or 0)


def test_blocks_3_rounds_then_tells_the_user(repo: Path) -> None:
    for active in (False, True, True):
        assert stop(repo, active=active, prek_exit=1).returncode == 2
    last = stop(repo, active=True, prek_exit=1)
    assert last.returncode == 0
    assert "systemMessage" in last.stdout
    assert commits(repo) == 0


def test_new_user_message_starts_the_count_again(repo: Path) -> None:
    for active in (False, True, True):
        stop(repo, active=active, prek_exit=1)
    # Without the reset, this is round 4 and exits 0.
    assert stop(repo, active=False, prek_exit=1).returncode == 2


def test_commits_all_changes_when_prek_passes(repo: Path) -> None:
    assert stop(repo, active=False, prek_exit=0).returncode == 0
    assert commits(repo) == 1
    assert git(repo, "status", "--porcelain") == ""
    assert git(repo, "log", "-1", "--format=%s") == MESSAGE


def test_no_empty_commit(repo: Path) -> None:
    stop(repo, active=False, prek_exit=0)
    assert stop(repo, active=False, prek_exit=0).returncode == 0
    assert commits(repo) == 1


def test_fixer_change_goes_into_the_next_commit(repo: Path) -> None:
    (repo / "fix.txt").write_text("no newline")
    # end-of-file-fixer changes fix.txt and fails the commit.
    assert stop(repo, active=False, prek_exit=0).returncode == 2
    assert stop(repo, active=True, prek_exit=0).returncode == 0
    assert commits(repo) == 1


def test_no_commit_on_main(tmp_path: Path) -> None:
    main = make_repo(tmp_path, "main")
    assert stop(main, active=False, prek_exit=0).returncode == 2
    assert commits(main) == 0


def test_lets_claude_stop_when_the_folder_is_gone(tmp_path: Path) -> None:
    # Without the try/except around os.chdir, the hook crashes with exit 1.
    assert stop(tmp_path / "gone", active=False, prek_exit=0).returncode == 0


if __name__ == "__main__":
    # No .pytest_cache: the Stop hook commits each untracked file.
    sys.exit(pytest.main([__file__, "-q", "--tb=short", "-p", "no:cacheprovider"]))
