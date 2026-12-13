#!/usr/bin/env bash
# Runs terraform test, the names check and the spec check in each component. Run it from the repo root.
# Each component has tests/*.tftest.hcl with mock_provider, and a spec.yaml. Needs no AWS access.
set -euo pipefail

hooks=code/gpu-inference/lib/hooks
config=code/gpu-inference/config
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The parts of each name (ADR 0017). region_code is empty until the first regional component.
project=$(yq .tags.Project "$config/tags.yaml")
region_code=$(yq .region_code "$config/regions/${REGION:-us-east-1}/region.yaml" 2>/dev/null || true)

for dir in code/gpu-inference/components/*; do
  name=$(basename "$dir")
  echo "== $name"

  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done

  terraform -chdir="$dir" init -backend=false -input=false >/dev/null
  terraform -chdir="$dir" test -no-color
  terraform -chdir="$dir" test -json -verbose >"$work/plans.json"
  yq -o json . "$dir/spec.yaml" >"$work/spec.json"

  python3 -I "$hooks/check-names.py" "$name" "$project" "$region_code" <"$work/plans.json"
  python3 -I "$hooks/check-spec.py" "$name" "$work/spec.json" <"$work/plans.json"
done
