#!/usr/bin/env bash
# Tests the retry limit of prek-on-stop.sh. prek runs it when a hook script changes.
set -euo pipefail

hook="$(cd "$(dirname "$0")/.." && pwd)/prek-on-stop.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
# Docs: https://git-scm.com/docs/githooks
mapfile -t git_vars < <(git rev-parse --local-env-vars)
unset "${git_vars[@]}"

# A repo with one changed file, so the hook runs prek.
# Its one hook exits with the code in the file prek-exit, next to the repo.
git init -q "$tmp/repo"
touch "$tmp/repo/new.txt"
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

export TMPDIR="$tmp"
unset PLUGIN_UNIX_SOCKET_DIR
fail=0

# check <expected exit> <stop_hook_active> <prek hook exit>
check() {
  echo "$3" >"$tmp/prek-exit"
  got=0
  jq -n --arg cwd "$tmp/repo" --argjson active "$2" \
    '{session_id: "s1", cwd: $cwd, stop_hook_active: $active}' | "$hook" 2>"$tmp/err" || got=$?
  if [ "$got" != "$1" ]; then
    echo "FAIL: want exit $1, got $got (stop_hook_active=$2, prek hook exit $3)"
    cat "$tmp/err"
    fail=1
  fi
}

# prek fails each time: the hook blocks 3 times, then lets Claude stop.
check 2 false 1
check 2 true 1
check 2 true 1
check 0 true 1

# A new message from the user starts the count again.
check 2 false 1
check 2 true 1

# prek passes: the hook lets Claude stop.
check 0 true 0

exit "$fail"
