#!/usr/bin/env bash
# Checks that the contract of each module is valid Terraform (#708, phase 2).
# The spec module is spec.yaml and the variables.tf of the module. terraform validate checks each key, type and reference.
# prek runs it in code/gpu-inference/ with the path of each changed spec.yaml or variables.tf (code/gpu-inference/prek.toml). Needs no AWS access.
# usage: spec-validate.sh modules/<group>/<block>/spec.yaml|variables.tf...
set -euo pipefail

# --- Variables ---

# The folder of each changed file is a module (ADR 0018). sort -u: a module with two changed files runs one time.
mapfile -t modules < <(for file in "$@"; do dirname "$file"; done | sort -u)
# The trap removes the generated .spec-check folder of each module.
trap 'for dir in "${modules[@]}"; do rm -rf "$dir/.spec-check"; done' EXIT

# --- Steps ---

for dir in "${modules[@]}"; do
  echo "== ${dir#modules/}"

  # Step 1: the spec and variables.tf become a module in .spec-check/spec/.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  cp "$dir/variables.tf" "$dir/.spec-check/spec/"

  # Step 2: the lock file pins the provider of the code. A spec with no code yet has no lock file.
  if [ -f "$dir/.terraform.lock.hcl" ]; then
    cp "$dir/.terraform.lock.hcl" "$dir/.spec-check/spec/"
  fi

  # Step 3: terraform validate on the spec module.
  terraform -chdir="$dir/.spec-check/spec" init \
    -backend=false \
    -input=false \
    -no-color \
    >/dev/null
  terraform -chdir="$dir/.spec-check/spec" validate -no-color
done
