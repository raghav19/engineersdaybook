#!/usr/bin/env bash
# Runs terraform test, the names check and the spec check in each component. Run it from the repo root.
# Needs no AWS access. Keeps the backend of an earlier tf-init.
set -euo pipefail
shopt -s nullglob

# Step 1: read the parts of each name from config/ (ADR 0017).
config=code/gpu-inference/config
project=$(yq .tags.Project "$config/tags.yaml")
# region_code comes with the first regional component. Until then it stays empty.
region_file="$config/regions/${REGION:-us-east-1}/region.yaml"
region_code=""
if [ -f "$region_file" ]; then
  region_code=$(yq .region_code "$region_file")
fi

# The plans and the spec of each component, as JSON files for the checks.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Step 2: test each component folder, one after the other.
# The first failure stops the hook.
for component in code/gpu-inference/components/*/; do
  # Remove the last slash, so basename gives the component name.
  component=${component%/}
  tests="$component/tests"
  echo "== $component"

  # Step 2a: each component needs a test.
  # The names check reads the plans of its runs.
  # nullglob (top of the file) gives an empty list when no file matches.
  test_files=("$tests"/*.tftest.hcl)
  if [ "${#test_files[@]}" -eq 0 ]; then
    echo "$component has no tests/*.tftest.hcl. Each component needs a mock test." >&2
    exit 1
  fi

  # Step 2b: each test file must mock AWS.
  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "${test_files[@]}"; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider. Each test must mock AWS." >&2; exit 1; }
  done

  # Step 2c: run the tests. The output is for a person to read.
  terraform -chdir="$component" init -backend=false -input=false >/dev/null
  terraform -chdir="$component" test -no-color

  # Step 2d: run the tests again as JSON. The two checks read the plan of each run.
  terraform -chdir="$component" test -json -verbose >"$work/plans.json"
  python3 -I code/gpu-inference/lib/hooks/check-names.py "$(basename "$component")" "$project" "$region_code" <"$work/plans.json"

  # Step 2e: each component needs a spec, the end state that the owner approves.
  if [ ! -f "$component/spec.yaml" ]; then
    echo "$component has no spec.yaml. Each component needs a spec." >&2
    exit 1
  fi
  yq -o json "$component/spec.yaml" >"$work/spec.json"
  python3 -I code/gpu-inference/lib/hooks/check-spec.py "$(basename "$component")" "$work/spec.json" <"$work/plans.json"
done
