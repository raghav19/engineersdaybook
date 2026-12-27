#!/usr/bin/env bash
# Checks that the code of one module makes exactly the end state of its spec.yaml (#708, phase 3).
# lib/hooks/module.sh runs it in each module folder (code/gpu-inference/prek.toml). Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The spec module, made from spec.yaml. The trap removes it, also after a failure.
spec=tests/spec
# init reads tests/spec-change.tftest.hcl, so its tests/base/ must exist, also when empty.
base=tests/base
trap 'rm -rf "$spec" "$base"' EXIT
# The spec module has no lock file. Without a lock file, init ignores TF_PLUGIN_CACHE_DIR and downloads the provider.
export TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true

# --- Steps ---

mkdir -p "$spec"
# git ignores each file in tests/spec/, so the Claude Code hooks do not see new files.
echo '*' >"$spec/.gitignore"

# Step 1: a plan does not show the lifecycle settings, so compare them with the spec.
# yq prints one line for each value: aws_s3_bucket.bucket.lifecycle.prevent_destroy = true
# Step 5 tests the conditions, so leave them out here.
# "|| true": grep fails when a module has no lifecycle block.
lifecycle_lines() {
  grep -F '.lifecycle.' | grep -vF -e '.precondition.' -e '.postcondition.' | sort || true
}
yq -o props '.resource' spec.yaml | lifecycle_lines >"$spec/approved.txt"
cat ./*.tf | yq -p hcl -o props '.resource' | lifecycle_lines >"$spec/code.txt"
if ! diff "$spec/approved.txt" "$spec/code.txt"; then
  echo "$PWD: the lifecycle settings are not the same as in spec.yaml (<). Change the code (>), not the spec." >&2
  exit 1
fi

# Step 2: make a small module from the spec and variables.tf, for tests/spec-vs-code.tftest.hcl.
# Terraform reads a .tf.json file as code. yq writes the YAML spec as JSON.
yq -o json spec.yaml >"$spec/spec.tf.json"
cp variables.tf "$spec/"
mkdir -p "$base"
# -backend=false: no AWS access.
terraform init \
  -backend=false \
  -input=false \
  -no-color \
  >/dev/null

# Step 3: run "spec" applies the spec into a mock state. Run "code" plans the code against it.
# Both runs get the values of tests/terraform.tfvars, so only the code can make a difference.
# terraform test passes also when the plan has changes, so step 4 reads the output.
# A failed run prints its error and no plan. "|| true" goes on, and step 4 then fails.
output=$(
  terraform test \
    -no-color \
    -verbose \
    -filter=tests/spec-vs-code.tftest.hcl \
    2>&1
) || true

# Step 4: pass only when the plan of run "code" has no change. Run "spec" is an apply, so it prints no plan.
# A missing line fails, also when a new Terraform changes the text.
if ! grep -qF "No changes. Your infrastructure matches the configuration." <<<"$output"; then
  # The output shows each difference, for example "~ noncurrent_days = 90 -> 30".
  echo "$output"
  echo "$PWD: the code does not make the end state of spec.yaml. Change the code, not the spec." >&2
  exit 1
fi

# Step 5: the bad-value tests. Each condition of the code must stop the same bad values as the spec.
if [[ -f tests/guards.tftest.hcl ]]; then
  if ! terraform test -no-color -filter=tests/guards.tftest.hcl; then
    echo "$PWD: a condition does not agree with tests/guards.tftest.hcl. Change the code, not the test." >&2
    exit 1
  fi
fi
