#!/usr/bin/env bash
# PostToolUse hook on Edit and Write: gives Claude the rulebook questions after each Terraform spec edit.
# Docs: https://code.claude.com/docs/en/hooks
set -uo pipefail

file=$(jq -r '.tool_input.file_path // empty')
[ "$(basename "$file")" = spec.yaml ] || exit 0

# The rulebook of the repo of the edited file. A repo with no rulebook gets no context.
root=$(git -C "$(dirname "$file")" rev-parse --show-toplevel 2>/dev/null) || exit 0
rules=lib/hooks/check-spec/terraform-rules.yaml
[ -f "$root/$rules" ] || exit 0

# A Terraform spec has resources. A SPIFFE spec does not.
[ "$(yq 'has("resources")' "$file")" = true ] || exit 0

questions=$(yq '.[] | "- " + .id + ": " + .ask' "$root/$rules") || exit 0

# Facts, not orders: text that reads like a command can trigger the prompt-injection defense.
jq -n --arg text "$rules sorts each value of a Terraform spec. The rules come in this order. The first rule with the answer yes sets the value, its spec form and its place:
$questions" '{hookSpecificOutput: {hookEventName: "PostToolUse", additionalContext: $text}}'
