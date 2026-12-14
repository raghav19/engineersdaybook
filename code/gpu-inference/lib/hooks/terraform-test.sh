#!/usr/bin/env bash
# Runs terraform test and the spec checks in each component. Run it from the repo root.
# Each component has a spec.yaml. Its tests/*.tftest.hcl use mock_provider. Needs no AWS access.
set -euo pipefail
# A glob with no match gives an empty list, not the pattern itself.
shopt -s nullglob

# --- Paths ---
hooks=code/gpu-inference/lib/hooks
checks=lib/hooks/check-spec
config=code/gpu-inference/config
region=${REGION:-us-east-1}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# --- Inputs of the names check (ADR 0017) ---
# region_code is empty until the first regional component.
project=$(yq .tags.Project "$config/tags.yaml")
region_code=$(yq .region_code "$config/regions/$region/region.yaml" 2>/dev/null || true)

# --- Config values for ${var.<name>} in a spec ---
# They come from config-builder itself, so the check also finds its errors.
# UV_PROJECT_ENVIRONMENT keeps the .venv out of tools/config-builder.
(cd code/gpu-inference && UV_PROJECT_ENVIRONMENT="$work/venv" uv run --quiet --locked --project tools/config-builder \
  tools/config-builder/config_builder.py config "clusters/$region/cluster.yaml" "$work/values.yaml" >/dev/null)

# --- Each component ---
for dir in code/gpu-inference/components/*; do
  name=$(basename "$dir")
  copy="$work/$name"
  tf_files=("$dir"/*.tf)
  echo "== $name"

  # --- Provider schema ---
  # providers schema needs an initialized backend, and the S3 backend needs AWS.
  # So init a copy with a local backend.
  mkdir "$copy"
  if [ "${#tf_files[@]}" -gt 0 ]; then
    cp "${tf_files[@]}" "$dir/.terraform.lock.hcl" "$copy/"
    printf 'terraform {\n  backend "local" {}\n}\n' >"$copy/backend_override.tf"
  else
    # With no .tf files, the provider pin of the spec gives the provider.
    yq -o json '{"terraform": {"required_providers": .terraform.required_providers[0]}}' "$dir/spec.yaml" >"$copy/versions.tf.json"
  fi
  terraform -chdir="$copy" init -input=false >/dev/null
  terraform -chdir="$copy" providers schema -json >"$work/schema.json"

  # --- Spec against the schema, before the code exists ---
  "$checks/terraform-schema.py" "$dir/spec.yaml" "$work/schema.json"
  # A component with only a spec.yaml stops here.
  [ "${#tf_files[@]}" -gt 0 ] || continue

  # --- Terraform test with mocks ---
  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done
  terraform -chdir="$dir" init -backend=false -input=false >/dev/null
  terraform -chdir="$dir" test -no-color
  # Each plan and state has a copy of the provider schema. Remove it to keep /tmp small.
  terraform -chdir="$dir" test -json -verbose | jq -c 'del(.test_plan.provider_schemas, .test_state.provider_schemas)' >"$work/plans.json"

  # --- Plans against the spec, after the code exists ---
  "$hooks/check-names.py" "$name" "$project" "$region_code" <"$work/plans.json"
  "$checks/terraform-plan.py" "$dir/spec.yaml" "$work/values.yaml" <"$work/plans.json"
done
