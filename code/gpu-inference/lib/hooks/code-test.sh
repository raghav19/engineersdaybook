#!/usr/bin/env bash
# The tests in tests/ of each changed component, then check-names.py on their plans (#708, phase 3, ADR 0017).
# prek gives the changed files. Run it from the repo root. Needs no AWS access.
set -euo pipefail

gpu=code/gpu-inference
# The parts of each name (ADR 0017). region_code is empty until the first regional component.
region=${REGION:-us-east-1}
project=$(yq .tags.Project "$gpu/config/tags.yaml")
region_code=$(yq .region_code "$gpu/config/regions/$region/region.yaml" 2>/dev/null || true)
# Terraform keeps its init files in the temp folder, so two hooks do not share a .terraform folder.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export TF_DATA_DIR=$work/terraform

for dir in $("$gpu/lib/hooks/common/changed-components.sh" "$@"); do
  # A component with no code yet has only its spec (phase 2).
  ls "$dir"/*.tf >/dev/null 2>&1 || continue
  echo "== $(basename "$dir")"
  # Each test has a mock_provider. The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done
  terraform -chdir="$dir" init -backend=false -input=false -no-color >/dev/null
  terraform -chdir="$dir" test -no-color
  terraform -chdir="$dir" test -json -verbose |
    "$gpu/lib/hooks/check-names.py" "$(basename "$dir")" "$project" "$region_code"
done
