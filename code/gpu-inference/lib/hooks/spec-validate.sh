#!/usr/bin/env bash
# Checks that the contract of one module is valid Terraform (#708, phase 2).
# The prek.toml of each module runs it in the module folder. Needs no AWS access.
set -euo pipefail

# --- Variables ---

# A generated folder for the spec module. The trap removes it, also after a failure.
work=.spec-check
trap 'rm -rf "$work"' EXIT
# The generated folder has no lock file. Without a lock file, init ignores TF_PLUGIN_CACHE_DIR and downloads the provider.
export TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true

# --- Steps ---

# Step 1: make a small module from the spec and variables.tf.
mkdir -p "$work/spec"
# git ignores each file in .spec-check/, so the Claude Code hooks do not see new files.
echo '*' >"$work/.gitignore"
# Terraform reads a .tf.json file as code. yq writes the YAML spec as JSON.
yq -o json spec.yaml >"$work/spec/spec.tf.json"
cp variables.tf "$work/spec/"

# Step 2: terraform validate checks each key, type and reference against the provider schema.
# -backend=false: no state, so no AWS access.
terraform -chdir="$work/spec" init \
  -backend=false \
  -input=false \
  -no-color \
  >/dev/null
terraform -chdir="$work/spec" validate -no-color
