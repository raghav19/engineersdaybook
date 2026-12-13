#!/usr/bin/env bash
# Runs terraform test in each component with a tests/ folder. Run it from the repo root.
# Needs no AWS access. Keeps the backend of an earlier tf-init.
set -euo pipefail
shopt -s nullglob

for tests in code/gpu-inference/components/*/tests; do
  component=$(dirname "$tests")
  echo "== $component"
  # The sandbox can reach AWS. A test with no mock provider can create real resources.
  for file in "$tests"/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider. Each test must mock AWS." >&2; exit 1; }
  done
  terraform -chdir="$component" init -backend=false -input=false >/dev/null
  terraform -chdir="$component" test -no-color
done
