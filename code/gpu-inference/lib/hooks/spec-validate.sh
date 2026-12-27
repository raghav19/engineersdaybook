#!/usr/bin/env bash
# Checks that the contract of one module is valid Terraform, and prints its mock plan (#708, phase 2, ADR 0019).
# lib/hooks/module.sh runs it in each module folder (code/gpu-inference/prek.toml). Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The spec module from spec.yaml, and the base module from the spec of main.
# The trap removes them, also after a failure.
spec=tests/spec
base=tests/base
trap 'rm -rf "$spec" "$base"' EXIT
# The spec module has no lock file. Without a lock file, init ignores TF_PLUGIN_CACHE_DIR and downloads the provider.
export TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true
# The commit of main to compare with. CI sets BASE (.github/workflows/checks.yaml).
commit=${BASE:-$(git merge-base origin/main HEAD)}

# --- Steps ---

# Step 1: make a small module from the spec and variables.tf.
mkdir -p "$spec"
# git ignores each file in tests/spec/, so the Claude Code hooks do not see new files.
echo '*' >"$spec/.gitignore"
# Terraform reads a .tf.json file as code. yq writes the YAML spec as JSON.
yq -o json spec.yaml >"$spec/spec.tf.json"
cp variables.tf "$spec/"

# Step 2: terraform validate checks each key, type and reference against the provider schema.
# -backend=false: no state, so no AWS access.
terraform -chdir="$spec" init \
  -backend=false \
  -input=false \
  -no-color \
  >/dev/null
terraform -chdir="$spec" validate -no-color

# Step 3: make the base module from the spec of main. A new module has no spec on main.
# init reads tests/spec-change.tftest.hcl, so tests/base/ must exist, also when empty.
mkdir -p "$base"
echo '*' >"$base/.gitignore"
# "./" makes the path relative to the module folder.
if git cat-file -e "$commit:./spec.yaml" 2>/dev/null; then
  git show "$commit:./spec.yaml" | yq -o json >"$base/spec.tf.json"
  git show "$commit:./variables.tf" >"$base/variables.tf"
  # A changed spec: the plan shows each update, replace and destroy on the spec of main.
  test=tests/spec-change.tftest.hcl
else
  # A new module: the plan of the spec from an empty state.
  test=tests/spec-review.tftest.hcl
fi

# Step 4: the mock plan of the spec, with the values of tests/terraform.tfvars. It fails on a bad value.
terraform init \
  -backend=false \
  -input=false \
  -no-color \
  >/dev/null
# -verbose prints the plan for the review. A failed run prints all output, with the error.
if ! output=$(terraform test -no-color -verbose -filter="$test" 2>&1); then
  echo "$output"
  exit 1
fi
# Prints only the plan of run "spec". -verbose also prints the mock state of run "base".
sed -n '/run "spec"/,$p' <<<"$output"

# Step 5: test the mock values of a new module now, not in its second PR.
# tests/spec-change.tftest.hcl compares the spec of main with the new spec. A new module has no spec on main, so step 4 did not run it.
# Here it compares the spec with itself, so the plan must have no changes. A change means that a mock value is missing.
if [[ $test == tests/spec-review.tftest.hcl ]]; then
  cp "$spec/spec.tf.json" "$spec/variables.tf" "$base/"
  output=$(terraform test -no-color -verbose -filter=tests/spec-change.tftest.hcl 2>&1) || true
  if ! grep -qF "No changes. Your infrastructure matches the configuration." <<<"$output"; then
    echo "$output"
    echo "$PWD: give each computed attribute a fixed value in tests/spec-change.tftest.hcl." >&2
    exit 1
  fi
fi
