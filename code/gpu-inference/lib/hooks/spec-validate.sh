#!/usr/bin/env bash
# Checks that the spec of each module is valid Terraform (#708, phase 2).
# terraform validate checks each key, type and reference of the spec, in the shape of Terraform JSON syntax.
# prek runs it when a spec.yaml changes. Run it from the repo root. Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The project folder, from the repo root.
gpu=code/gpu-inference
# Each folder in modules/ with a spec.yaml is a module, at any depth (ADR 0018).
mapfile -t modules < <(find "$gpu/modules" -name spec.yaml -exec dirname {} \; | sort)
# The trap removes the generated .spec-check folder of each module.
trap 'find "$gpu/modules" -name .spec-check -prune -exec rm -rf {} +' EXIT

# --- Steps ---

for dir in "${modules[@]}"; do
  echo "== ${dir#"$gpu"/modules/}"

  # Step 1: the spec becomes a module in .spec-check/spec/.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"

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
