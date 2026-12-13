#!/usr/bin/env bash
# PreToolUse hook on Bash and AWS run_script: denies deletes and state reads that print secrets.
# Docs: https://code.claude.com/docs/en/hooks
set -euo pipefail

input=$(cat)
command=$(jq -r '.tool_input.command // empty' <<<"$input")
# The AWS MCP run_script tool sends Python in .code.
code=$(jq -r '.tool_input.code // empty' <<<"$input")

deny() {
  jq -n '{hookSpecificOutput: {
    hookEventName: "PreToolUse",
    permissionDecision: "deny",
    permissionDecisionReason: "This deletes resources or prints secrets from the state. The agent must not run it. Stop, and give the user the exact command to run on the host."
  }}'
  exit 0
}

# shortcut: a text match only. A wrapper script passes. The IAM role is the boundary.
# Trap: a search or a commit message with these words is denied too. Use other words.
case "$command" in
  *"terraform destroy"* | *"terraform -chdir="*" destroy"* | *"apply"*" -destroy"* | \
  *"terraform state rm"* | *"terraform state push"* | *"terraform state pull"* | \
  *"terraform output -json"* | *"terraform output -raw"* | *"terraform show -json"* | \
  *"just down"* | *"tf-destroy"* | \
  *"aws "*" delete-"* | *"aws "*" terminate-"* | *"aws s3 rm "* | *"aws s3 rb "* | \
  *"kubectl delete"* | *"kubectl "*" delete "* | *"flux delete"*)
    deny
    ;;
esac

# boto3 operation names, for example operation_name="DeleteBucket".
case "$code" in
  *'"Delete'* | *"'Delete"* | *'"Terminate'* | *"'Terminate"*)
    deny
    ;;
esac
