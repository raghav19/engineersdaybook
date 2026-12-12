#!/usr/bin/env bash
# Runs terraform test in each component that has a tests/ folder. The prek hook terraform-test runs this script from the repo root.
# init -backend=false installs the providers with no AWS access, and keeps the backend of an earlier tf-init.
set -euo pipefail
shopt -s nullglob

for tests in code/gpu-inference/components/*/tests; do
  component=$(dirname "$tests")
  echo "== $component"
  terraform -chdir="$component" init -backend=false -input=false >/dev/null
  terraform -chdir="$component" test -no-color
done
