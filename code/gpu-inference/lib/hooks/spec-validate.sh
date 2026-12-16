#!/usr/bin/env bash
# Checks that the spec of each module is valid Terraform (#708, phase 2).
# terraform validate checks each key, type and reference of the spec, in the shape of Terraform JSON syntax.
# prek runs it in code/gpu-inference/ with the path of each changed spec.yaml (code/gpu-inference/prek.toml). Needs no AWS access.
# usage: spec-validate.sh modules/<group>/<block>/spec.yaml...
set -euo pipefail

# --- Variables ---

# The trap removes the generated .spec-check folder of each module.
trap 'for spec in "$@"; do rm -rf "$(dirname "$spec")/.spec-check"; done' EXIT

# --- Steps ---

for spec in "$@"; do
  # The folder of the spec is the module (ADR 0018).
  dir=$(dirname "$spec")
  echo "== ${dir#modules/}"

  # Step 1: the spec becomes a module in .spec-check/spec/.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$spec" >"$dir/.spec-check/spec/spec.tf.json"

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
