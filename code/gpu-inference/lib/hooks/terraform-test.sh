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

# The config values come from config-builder itself, so the check also finds its errors.
# UV_PROJECT_ENVIRONMENT keeps the .venv out of tools/config-builder.
(cd code/gpu-inference && UV_PROJECT_ENVIRONMENT="$work/venv" uv run --quiet --locked --project tools/config-builder \
  tools/config-builder/config_builder.py config "clusters/${REGION:-us-east-1}/cluster.yaml" "$work/values.yaml" >/dev/null)

for dir in code/gpu-inference/components/*; do
  name=$(basename "$dir")
  echo "== $name"

  # providers schema needs an initialized backend, and the S3 backend needs AWS.
  # So init a copy with a local backend.
  mkdir "$work/$name"
  if compgen -G "$dir/*.tf" >/dev/null; then
    cp "$dir"/*.tf "$dir/.terraform.lock.hcl" "$work/$name/"
    printf 'terraform {\n  backend "local" {}\n}\n' >"$work/$name/backend_override.tf"
  else
    # With no .tf files, the provider pin of the spec gives the provider.
    yq -o json '{"terraform": {"required_providers": .terraform.required_providers[0]}}' "$dir/spec.yaml" >"$work/$name/versions.tf.json"
  fi
  terraform -chdir="$work/$name" init -input=false >/dev/null
  terraform -chdir="$work/$name" providers schema -json >"$work/schema.json"

  # A component with only a spec.yaml gets the spec mode.
  if ! compgen -G "$dir/*.tf" >/dev/null; then
    lib/hooks/check-spec/terraform.py "$dir/spec.yaml" "$work/schema.json"
    continue
  fi

  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done

  terraform -chdir="$dir" init -backend=false -input=false >/dev/null
  terraform -chdir="$dir" test -no-color
  # Each plan and state has a copy of the provider schema. Remove it to keep /tmp small.
  terraform -chdir="$dir" test -json -verbose | jq -c 'del(.test_plan.provider_schemas, .test_state.provider_schemas)' >"$work/plans.json"

  "$hooks/check-names.py" "$name" "$project" "$region_code" <"$work/plans.json"
  lib/hooks/check-spec/terraform.py "$dir/spec.yaml" "$work/schema.json" "$work/values.yaml" <"$work/plans.json"
done
