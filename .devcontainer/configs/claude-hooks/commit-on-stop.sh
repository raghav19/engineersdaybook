#!/usr/bin/env bash
# Stop hook: commits all changes before Claude ends its turn. The git hooks run prek on the commit.
# Docs: https://code.claude.com/docs/en/hooks
set -uo pipefail

# Claude Code sends JSON on stdin, with cwd and stop_hook_active.
input=$(cat)

# Up to 3 fix rounds. The file has one line for each round.
# A new user message clears the file.
# The file is outside the repo, because prek checks each new file in the repo.
rounds="${TMPDIR:-/tmp}/commit-on-stop-$(jq -r .session_id <<<"$input")"
[ "$(jq -r .stop_hook_active <<<"$input")" = "true" ] || rm -f "$rounds"

# The hook starts in the session folder. Go to the repo where Claude works.
# shortcut: only the repo of the session cwd, so work in a worktree that Claude did not cd into stays uncommitted. If that occurs, look at each worktree.
cd "$(jq -r .cwd <<<"$input")" || exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
[ -f prek.toml ] || exit 0
[ -n "$(git status --porcelain)" ] || exit 0

# nono lets the agent bind a socket only in PLUGIN_UNIX_SOCKET_DIR. The tflint AWS plugin binds in TMPDIR.
export TMPDIR="${PLUGIN_UNIX_SOCKET_DIR:-${TMPDIR:-/tmp}}"

commit() { git add -A && git commit -q -m "chore: save the work of the agent at the end of the turn" 2>&1; }

# A fixer hook (end-of-file-fixer, terraform fmt) changes files and fails the first commit. The second commit gets its fixes.
if ! output=$(commit) && ! output=$(commit); then
  echo round >>"$rounds"
  round=$(wc -l <"$rounds")
  if [ "$round" -gt 3 ]; then
    # Exit 0 lets Claude stop. The user sees systemMessage.
    jq -n --arg root "$root" \
      '{systemMessage: "The commit failed 3 times in \($root). The changes are staged, not committed. Look at the prek output above."}'
    exit 0
  fi
  # Only exit 2 blocks the stop. Claude gets stderr.
  echo "$output" >&2
  echo "The commit failed. Fix the cause. The hook commits again at the next stop. Do not skip a hook without the user's yes." >&2
  [ "$round" -lt 3 ] || echo "This is the last try. If the commit fails again, tell the user what fails and why." >&2
  exit 2
fi
