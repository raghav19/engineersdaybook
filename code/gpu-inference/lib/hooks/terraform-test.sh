#!/usr/bin/env bash
# Runs terraform test and the names check in each component. Run it from the repo root.
# Needs no AWS access. Keeps the backend of an earlier tf-init.
set -euo pipefail
shopt -s nullglob

# The parts of each name (ADR 0017). region_code comes with the first regional component.
config=code/gpu-inference/config
project=$(yq .tags.Project "$config/tags.yaml")
region_file="$config/regions/${REGION:-us-east-1}/region.yaml"
region_code=""
if [ -f "$region_file" ]; then
  region_code=$(yq .region_code "$region_file")
fi

for component in code/gpu-inference/components/*/; do
  component=${component%/}
  tests="$component/tests"
  echo "== $component"
  # Each component needs a test: the names check reads the plans of its runs.
  compgen -G "$tests/*.tftest.hcl" >/dev/null || { echo "$component has no tests/*.tftest.hcl. Each component needs a mock test." >&2; exit 1; }
  # The sandbox can reach AWS. A test with no mock provider can create real resources.
  for file in "$tests"/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider. Each test must mock AWS." >&2; exit 1; }
  done
  terraform -chdir="$component" init -backend=false -input=false >/dev/null
  terraform -chdir="$component" test -no-color
  # The names of ADR 0017, from the plans of the mock tests.
  terraform -chdir="$component" test -json -verbose |
    python3 -I code/gpu-inference/lib/hooks/check-names.py "$(basename "$component")" "$project" "$region_code"
done
