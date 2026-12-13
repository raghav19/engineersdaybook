#!/usr/bin/env bash
# Tests prek-on-edit.sh with a repo whose one hook passes or fails on demand. prek runs it when a hook script changes.
set -euo pipefail

hook="$(cd "$(dirname "$0")/.." && pwd)/prek-on-edit.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
# Docs: https://git-scm.com/docs/githooks
mapfile -t git_vars < <(git rev-parse --local-env-vars)
unset "${git_vars[@]}"

# A repo with two new files. Its one hook exits with the code in the file prek-exit, next to the repo.
git init -q "$tmp/repo"
touch "$tmp/repo/notes.txt" "$tmp/repo/main.tf"
cat >"$tmp/repo/prek.toml" <<'EOF'
[[repos]]
repo = "local"
[[repos.hooks]]
id = "exit-code"
name = "exit code"
language = "system"
entry = "sh -c 'exit $(cat ../prek-exit)'"
pass_filenames = false
always_run = true
EOF
mkdir "$tmp/outside"

export TMPDIR="$tmp"
unset PLUGIN_UNIX_SOCKET_DIR
fail=0

# check <expected exit> <edited file> <prek hook exit>
check() {
  echo "$3" >"$tmp/prek-exit"
  got=0
  jq -n --arg file "$2" '{tool_input: {file_path: $file}}' | "$hook" 2>"$tmp/err" || got=$?
  if [ "$got" != "$1" ]; then
    echo "FAIL: want exit $1, got $got (edited $2, prek hook exit $3)"
    cat "$tmp/err"
    fail=1
  fi
}

# Each file type starts prek, not only Terraform files.
check 2 "$tmp/repo/notes.txt" 1
check 2 "$tmp/repo/main.tf" 1
check 0 "$tmp/repo/notes.txt" 0

# A file outside a repo has no checks.
check 0 "$tmp/outside/x.txt" 1

exit "$fail"
