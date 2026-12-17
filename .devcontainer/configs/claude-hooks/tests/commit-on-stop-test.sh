#!/usr/bin/env bash
# Tests the commit and the retry limit of commit-on-stop.sh. prek runs it when a hook script changes.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
hook="$here/commit-on-stop.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
# Docs: https://git-scm.com/docs/githooks
mapfile -t git_vars < <(git rev-parse --local-env-vars)
unset "${git_vars[@]}"

# A commit runs prek through the git hooks of this repo, in the sandbox and in CI.
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0="$here/../git-hooks"
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com

# Two repos: "repo" on a feature branch and "main" on main.
# Its hook exit-code exits with the code in the file prek-exit, next to the repos.
for name in repo main; do
  git init -q -b "$name" "$tmp/$name"
  cat >"$tmp/$name/prek.toml" <<'EOF'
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
EOF
done

export TMPDIR="$tmp"
# A caller (prek run with SKIP=no-commit-to-branch) can skip the main check of the test commits.
unset PLUGIN_UNIX_SOCKET_DIR SKIP PREK_SKIP
fail=0

# check <expected exit> <stop_hook_active> <prek hook exit> [repo]
check() {
  echo "$3" >"$tmp/prek-exit"
  got=0
  jq -n --arg cwd "$tmp/${4:-repo}" --argjson active "$2" \
    '{session_id: "s1", cwd: $cwd, stop_hook_active: $active}' | "$hook" >"$tmp/out" 2>"$tmp/err" || got=$?
  if [ "$got" != "$1" ]; then
    echo "FAIL: want exit $1, got $got (stop_hook_active=$2, prek hook exit $3, repo ${4:-repo})"
    cat "$tmp/err"
    fail=1
  fi
}

# want <description> <condition...>
want() {
  local what=$1
  shift
  "$@" || { echo "FAIL: $what"; fail=1; }
}

commits() { git -C "$tmp/repo" rev-list --count --all; }

# prek fails each time: the hook blocks 3 times, then lets Claude stop and tells the user.
check 2 false 1
check 2 true 1
grep -q "last try" "$tmp/err" && echo "FAIL: last-try text in round 2" && fail=1
check 2 true 1
want "last-try text in round 3" grep -q "last try" "$tmp/err"
check 0 true 1
want "systemMessage in round 4" jq -e .systemMessage "$tmp/out" >/dev/null
want "no commit after 4 failed rounds" [ "$(commits)" = 0 ]

# A new message from the user starts the count again.
check 2 false 1

# prek passes: the hook commits all changes with the fixed message.
check 0 true 0
want "one commit" [ "$(commits)" = 1 ]
want "clean tree" [ -z "$(git -C "$tmp/repo" status --porcelain)" ]
want "fixed message" [ "$(git -C "$tmp/repo" log -1 --format=%s)" = "chore: save the work of the agent at the end of the turn" ]

# No changes: no commit.
check 0 false 0
want "no empty commit" [ "$(commits)" = 1 ]

# A fixer changes a file on the first commit. The second commit gets its fix and uses no round.
printf 'no newline' >"$tmp/repo/fix.txt"
check 0 false 0
want "fixer commit" [ "$(commits)" = 2 ]

# On main, prek stops the commit.
check 2 false 0 main
want "no commit on main" [ -z "$(git -C "$tmp/main" rev-list --all)" ]

exit "$fail"
