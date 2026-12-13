#!/usr/bin/env bash
# PreToolUse hook on Bash and AWS run_script: denies deletes and state reads that print secrets.
# Docs: https://code.claude.com/docs/en/hooks
set -euo pipefail

input=$(cat)
# Bash sends .command. The AWS MCP run_script tool sends Python in .code.
text=$(jq -r '.tool_input.command // .tool_input.code // empty' <<<"$input")

# shortcut: a text match only. A wrapper script or a variable passes. The IAM role is the boundary.
# Trap: a commit message with these words is denied too. Write the message in other words.
# No pipe or semicolon between the tool name and the verb, so the match stays in one command.
rules=(
  '(^|[[:space:];&|(])terraform[^|;&]*[[:space:]](destroy|apply[^|;&]*-destroy)\b'
  '(^|[[:space:];&|(])terraform[^|;&]*[[:space:]]state[[:space:]]+(rm|push|pull)\b'
  '(^|[[:space:];&|(])terraform[^|;&]*[[:space:]](output|show)[^|;&]*-(json|raw)\b'
  '(^|[[:space:];&|(])just[^|;&]*[[:space:]](down|tf-destroy)\b'
  '(^|[[:space:];&|(])aws[^|;&]*[[:space:]](delete-|terminate-|s3[[:space:]]+r[mb]\b)'
  '(^|[[:space:];&|(])(kubectl|flux)[^|;&]*[[:space:]]delete\b'
  # boto3 operation names in run_script, for example operation_name="DeleteBucket".
  "[\"'](Delete|Terminate)[A-Z][A-Za-z]*[\"']"
)

for rule in "${rules[@]}"; do
  if grep -qE -- "$rule" <<<"$text"; then
    jq -n '{hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: "This deletes resources or prints secrets from the state. The agent must not run it. Stop, and give the user the exact command to run on the host."
    }}'
    exit 0
  fi
done
