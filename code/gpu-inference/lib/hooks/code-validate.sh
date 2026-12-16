#!/usr/bin/env bash
# Checks that the code of one module makes exactly the end state of its spec.yaml (#708, phase 3).
# The prek.toml of each module runs it in the module folder. Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The fixed test file is next to this script. $0 is the path of this script.
spec_vs_code="$(dirname "$0")/spec-vs-code.tftest.hcl"
# A generated folder for the spec module and the test output. The trap removes it, also after a failure.
work=.spec-check
trap 'rm -rf "$work"' EXIT

# --- Steps ---

# Step 1: make a small module from the spec and variables.tf. The fixed test file goes next to it.
mkdir -p "$work/spec"
# git ignores each file in .spec-check/, so the Claude Code hooks do not see new files.
echo '*' >"$work/.gitignore"
# Terraform reads a .tf.json file as code. yq writes the YAML spec as JSON.
yq -o json spec.yaml >"$work/spec/spec.tf.json"
cp variables.tf "$work/spec/"
cp "$spec_vs_code" "$work/"
# -test-directory: the test file is in .spec-check/, not in tests/. -backend=false: no AWS access.
terraform init \
  -backend=false \
  -input=false \
  -no-color \
  -test-directory="$work" \
  >/dev/null

# Step 2: run "spec" applies the spec into a mock state. Run "code" plans the code against it.
# Both runs get the values of inputs.tfvars, so only the code can make a difference.
# A failed run writes no plan. "|| true" goes on, and step 4 then fails and prints the error.
terraform test \
  -json \
  -verbose \
  -test-directory="$work" \
  -var-file=inputs.tfvars \
  >"$work/test.json" ||
  true

# Step 3: keep the action of each resource in run "code", for example ["no-op"] or ["create"].
# The JSON has one object on each line. --null-input with "inputs" reads all of them.
# []? skips the lines with no plan.
jq \
  --null-input \
  '[inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions]' \
  "$work/test.json" \
  >"$work/actions.json"

# Step 4: pass when there are actions and each one is no-op.
# No actions means that the run failed. --exit-status: jq exits 1 when the result is false.
if ! jq --exit-status 'length > 0 and all(. == ["no-op"])' "$work/actions.json" >/dev/null; then
  # The text output shows each difference, for example "~ noncurrent_days = 90 -> 30".
  terraform test \
    -no-color \
    -verbose \
    -test-directory="$work" \
    -var-file=inputs.tfvars ||
    true
  echo "$PWD: the code does not make the end state of spec.yaml. Change the code, not the spec." >&2
  exit 1
fi
