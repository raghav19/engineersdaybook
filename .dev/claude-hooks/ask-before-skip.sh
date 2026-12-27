#!/usr/bin/env bash
# PreToolUse hook on Bash: asks the user before a command skips a git hook.
# Docs: https://code.claude.com/docs/en/hooks
set -euo pipefail

command=$(jq -r .tool_input.command)

# shortcut: a text match only. `git commit -n` and wrapper scripts pass.
# An empty SKIP= (a space or the end follows) skips no hook. A quote after SKIP= still asks.
case "$command" in
  *SKIP=[![:space:]]* | *--no-verify*)
    jq -n '{hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "ask",
      permissionDecisionReason: "This command skips a git hook. A skip needs your yes."
    }}'
    ;;
esac
