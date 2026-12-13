#!/usr/bin/env bash
# Runs terraform test and the names check in each component. Run it from the repo root.
# Needs no AWS access. Keeps the backend of an earlier tf-init.
set -euo pipefail
shopt -s nullglob

# Step 0: test the rules of the names check. Sample bad names must fail.
python3 -I code/gpu-inference/lib/hooks/check-names.py --selftest

# Step 1: read the parts of each name from config/ (ADR 0017).
config=code/gpu-inference/config
project=$(yq .tags.Project "$config/tags.yaml")
# region_code comes with the first regional component. Until then it stays empty.
region_file="$config/regions/${REGION:-us-east-1}/region.yaml"
region_code=""
if [ -f "$region_file" ]; then
  region_code=$(yq .region_code "$region_file")
fi

# Step 2: test each component folder, one after the other.
# The first failure stops the hook.
for component in code/gpu-inference/components/*/; do
  # Remove the last slash, so basename gives the component name.
  component=${component%/}
  tests="$component/tests"
  echo "== $component"

  # Step 2a: each component needs a test.
  # The names check reads the plans of its runs.
  compgen -G "$tests/*.tftest.hcl" >/dev/null || { echo "$component has no tests/*.tftest.hcl. Each component needs a mock test." >&2; exit 1; }

  # Step 2b: each test file must mock AWS.
  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$tests"/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider. Each test must mock AWS." >&2; exit 1; }
  done

  # Step 2c: run the tests. The output is for a person to read.
  terraform -chdir="$component" init -backend=false -input=false >/dev/null
  terraform -chdir="$component" test -no-color

  # Step 2d: run the tests again as JSON. check-names.py reads the plan of each run.
  terraform -chdir="$component" test -json -verbose |
    python3 -I code/gpu-inference/lib/hooks/check-names.py "$(basename "$component")" "$project" "$region_code"
done
