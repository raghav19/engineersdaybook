#!/usr/bin/env bash
# Tests spec-rules-context.sh with a sample rulebook and specs. prek runs it when a hook script changes.
set -euo pipefail

hook="$(cd "$(dirname "$0")/.." && pwd)/spec-rules-context.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# A commit in a worktree sets GIT_DIR. With it, git init changes the real clone.
# Docs: https://git-scm.com/docs/githooks
mapfile -t git_vars < <(git rev-parse --local-env-vars)
unset "${git_vars[@]}"

# A repo with a Terraform spec, a SPIFFE spec and a rulebook of two rules.
git init -q "$tmp/repo"
mkdir -p "$tmp/repo/lib/hooks/check-spec" "$tmp/repo/net" "$tmp/repo/host"
cat >"$tmp/repo/lib/hooks/check-spec/terraform-rules.yaml" <<'EOF'
- id: secret
  ask: Is it a secret?
  why: A secret must not be in the plan.
  detect: "schema: sensitive"
  spec: none
  place: write-only argument
- id: literal
  ask: Can you choose one fixed value?
  why: The value does not change.
  detect: all other values
  spec: the literal
  place: literal in the .tf file
EOF
echo 'resources: {}' >"$tmp/repo/net/spec.yaml"
echo 'node-attestation: {}' >"$tmp/repo/host/spec.yaml"
echo 'resources: {}' >"$tmp/repo/net/notes.yaml"
mkdir "$tmp/outside"
echo 'resources: {}' >"$tmp/outside/spec.yaml"

fail=0

# check <expected context, empty for none> <edited file>
check() {
  out=$(jq -n --arg file "$2" '{tool_input: {file_path: $file}}' | "$hook")
  got=""
  [ -n "$out" ] && got=$(jq -r '.hookSpecificOutput | select(.hookEventName == "PostToolUse") | .additionalContext' <<<"$out")
  if [ "$got" != "$1" ]; then
    printf 'FAIL: edited %s\nwant: %s\ngot:  %s\n' "$2" "$1" "$got"
    fail=1
  fi
}

# The questions come in rule order.
want="$(
  cat <<'EOF'
lib/hooks/check-spec/terraform-rules.yaml sorts each value of a Terraform spec. The rules come in this order. The first rule with the answer yes sets the value, its spec form and its place:
- secret: Is it a secret?
- literal: Can you choose one fixed value?
EOF
)"
check "$want" "$tmp/repo/net/spec.yaml"

# Only a Terraform spec gets the questions.
check "" "$tmp/repo/host/spec.yaml"
check "" "$tmp/repo/net/notes.yaml"
check "" "$tmp/outside/spec.yaml"

# With no rulebook, the hook gives no context.
rm "$tmp/repo/lib/hooks/check-spec/terraform-rules.yaml"
check "" "$tmp/repo/net/spec.yaml"

exit "$fail"
