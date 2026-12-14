#!/usr/bin/env bash
# Loop A of the spec check (#708, phase 2): the spec of each component is valid Terraform.
# prek runs it when a spec.yaml changes. Run it from the repo root. Needs no AWS access.
# terraform validate checks each key, type and reference of the spec, in the shape of Terraform JSON syntax.
set -euo pipefail

# The project folder, from the repo root.
gpu=code/gpu-inference
# The trap removes the generated .spec-check folder of each component.
trap 'rm -rf "$gpu"/components/*/.spec-check' EXIT

for dir in "$gpu"/components/*; do
  echo "== $(basename "$dir")"
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  # The lock file pins the provider of the code. A spec with no code yet has no lock file.
  if [ -f "$dir/.terraform.lock.hcl" ]; then
    cp "$dir/.terraform.lock.hcl" "$dir/.spec-check/spec/"
  fi
  terraform -chdir="$dir/.spec-check/spec" init \
    -backend=false \
    -input=false \
    -no-color \
    >/dev/null
  terraform -chdir="$dir/.spec-check/spec" validate -no-color
done
