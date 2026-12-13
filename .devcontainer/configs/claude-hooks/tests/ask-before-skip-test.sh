#!/usr/bin/env bash
# Tests ask-before-skip.sh with sample commands. prek runs it when a hook script changes.
set -euo pipefail

hook="$(dirname "$0")/../ask-before-skip.sh"
fail=0

# check <expected: ask|allow> <command>
check() {
  out=$(jq -n --arg c "$2" '{tool_input: {command: $c}}' | "$hook")
  got=allow
  [ -n "$out" ] && got=$(jq -r .hookSpecificOutput.permissionDecision <<<"$out")
  if [ "$got" != "$1" ]; then
    echo "FAIL: want $1, got $got: $2"
    fail=1
  fi
}

check ask 'SKIP=ruff git commit -m x'
check ask 'SKIP=ruff,ty prek run'
check ask 'SKIP="ruff" git commit -m x'
check ask 'cd repo && SKIP=gitleaks git commit -m x'
check ask 'git commit --no-verify -m x'

# An empty SKIP= skips no hook.
check allow 'SKIP= prek run --all-files'
check allow 'echo SKIP='
check allow 'git commit -m x'
check allow 'prek run --files a.sh'

exit "$fail"
