#!/usr/bin/env bash
# Stop hook: runs prek on the changed files before Claude ends its turn.
# Docs: https://code.claude.com/docs/en/hooks
set -uo pipefail

input=$(cat)

# One fix round only: a failure that Claude cannot fix must not loop.
if [ "$(jq -r .stop_hook_active <<<"$input")" = "true" ]; then
  exit 0
fi

cd "$(jq -r .cwd <<<"$input")" || exit 0
root=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
[ -f prek.toml ] || exit 0

# The committed and uncommitted changes since the branch left main, and the new files.
base=$(git merge-base origin/main HEAD) || exit 0
mapfile -t files < <(git diff --name-only "$base"; git ls-files --others --exclude-standard)
[ "${#files[@]}" -gt 0 ] || exit 0

# Not a commit, so the branch check does not apply.
if ! output=$(SKIP=no-commit-to-branch prek run --files "${files[@]}" 2>&1); then
  # Exit 2 blocks the stop. Claude gets stderr as the reason.
  echo "$output" >&2
  echo "prek failed. Fix the cause. Do not skip a hook without the user's yes." >&2
  exit 2
fi
