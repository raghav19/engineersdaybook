#!/usr/bin/env bash
# PostToolUse hook on Edit and Write: runs prek on each edited Terraform file, so Claude fixes it at once.
# Docs: https://code.claude.com/docs/en/hooks
set -uo pipefail

file=$(jq -r '.tool_input.file_path // empty')
case "$file" in
  *.tf | *.tftest.hcl) ;;
  *) exit 0 ;;
esac

root=$(git -C "$(dirname "$file")" rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
[ -f prek.toml ] || exit 0

# nono lets the agent bind a socket only in PLUGIN_UNIX_SOCKET_DIR. The tflint AWS plugin binds in TMPDIR.
export TMPDIR="${PLUGIN_UNIX_SOCKET_DIR:-${TMPDIR:-/tmp}}"

# Not a commit, so the branch check does not apply.
if ! output=$(SKIP=no-commit-to-branch prek run --files "$(realpath --relative-to="$root" "$file")" 2>&1); then
  # Exit 2 sends stderr to Claude. The edit stays.
  echo "$output" >&2
  echo "prek failed on $file. Fix the cause before the next step." >&2
  exit 2
fi
