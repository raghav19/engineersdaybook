#!/usr/bin/env bash
# Stop and SubagentStop hook: runs prek on the changed files before Claude or a subagent ends its turn.
# Docs: https://code.claude.com/docs/en/hooks
set -uo pipefail

# Claude Code sends JSON on stdin, with cwd and stop_hook_active.
input=$(cat)

# Up to 3 fix rounds. The file has one line for each round.
# A new user message clears the file.
# The file is outside the repo, because prek checks each new file in the repo.
rounds="${TMPDIR:-/tmp}/prek-on-stop-$(jq -r .session_id <<<"$input")"
[ "$(jq -r .stop_hook_active <<<"$input")" = "true" ] || rm -f "$rounds"

# The hook starts in the session folder. Go to the repo where Claude works.
cd "$(jq -r .cwd <<<"$input")" || exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
[ -f prek.toml ] || exit 0

# prek alone checks only staged files. Give it the changes since the last commit, and new files.
# The commit hook checked the committed files already.
mapfile -t files < <(git diff --name-only HEAD; git ls-files --others --exclude-standard)
[ "${#files[@]}" -gt 0 ] || exit 0

# nono lets the agent bind a socket only in PLUGIN_UNIX_SOCKET_DIR. The tflint AWS plugin binds in TMPDIR.
export TMPDIR="${PLUGIN_UNIX_SOCKET_DIR:-${TMPDIR:-/tmp}}"

# Not a commit, so the branch check does not apply.
if ! output=$(SKIP=no-commit-to-branch prek run --files "${files[@]}" 2>&1); then
  echo round >>"$rounds"
  [ "$(wc -l <"$rounds")" -le 3 ] || exit 0
  # prek exits 1, but only exit 2 blocks the stop. Claude gets stderr.
  echo "$output" >&2
  echo "prek failed. Fix the cause. Do not skip a hook without the user's yes." >&2
  exit 2
fi
