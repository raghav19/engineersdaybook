#!/usr/bin/env bash
# Makes the spec of the component $1 a Terraform module in the folder $2: spec.yaml becomes spec.tf.json (Terraform JSON syntax).
set -euo pipefail

dir=$1
out=$2
mkdir -p "$out"
yq -o json "$dir/spec.yaml" >"$out/spec.tf.json"
# The lock file pins the provider of the code. A spec with no code yet has no lock file.
if [ -f "$dir/.terraform.lock.hcl" ]; then
  cp "$dir/.terraform.lock.hcl" "$out/"
fi
