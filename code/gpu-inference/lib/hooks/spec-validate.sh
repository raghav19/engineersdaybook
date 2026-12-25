#!/usr/bin/env bash
# Checks that the contract of one module is valid Terraform, and prints its mock plan (#708, phase 2, ADR 0019).
# lib/hooks/each-module.sh runs it in each module folder (code/gpu-inference/prek.toml). Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The spec module, made from spec.yaml. The trap removes it, also after a failure.
spec=tests/spec
trap 'rm -rf "$spec"' EXIT
# The spec module has no lock file. Without a lock file, init ignores TF_PLUGIN_CACHE_DIR and downloads the provider.
export TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true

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

# Step 3: the mock plan of the spec, with the values of tests/terraform.tfvars. It fails on a bad value.
# -verbose prints the plan for the review.
terraform init \
  -backend=false \
  -input=false \
  -no-color \
  >/dev/null
terraform test \
  -no-color \
  -verbose \
  -filter=tests/spec-review.tftest.hcl
