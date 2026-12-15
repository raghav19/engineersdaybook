#!/usr/bin/env bash
# Checks that the spec of each component is valid Terraform (#708, phase 2).
# terraform validate checks each key, type and reference of the spec, in the shape of Terraform JSON syntax.
# A plan-only run with the config values checks each variable value. tflint checks the AWS rules for each value.
# prek runs it when a spec.yaml changes, and gives the changed files. Run it from the repo root. Needs no AWS access.
# With no file, it checks each component.
set -euo pipefail

# --- Variables ---

# The project folder, from the repo root.
gpu=code/gpu-inference
# The fixed test file of the plan-only run.
spec_plan=lib/hooks/check-spec/spec-plan.tftest.hcl
# The tflint rules. tflint --chdir needs a full path.
tflint_config=$PWD/$gpu/.tflint.hcl
# The region of the config values. REGION selects another region.
region=${REGION:-us-east-1}
# A temporary folder for the config values. The trap also removes the .spec-check folder of each component.
work=$(mktemp -d)
trap 'rm -rf "$work" "$gpu"/components/*/.spec-check' EXIT
# The components of the changed files. A file in components/<name>/ selects that component.
# Each other file (config/, a hook script, .tflint.hcl, a fixed test file) can change each component, so it selects all.
# The keys of the array are the component folders, so each component runs once.
declare -A selected
for file in "$@"; do
  case "$file" in
    "$gpu"/components/*/*)
      name=${file#"$gpu"/components/}
      selected["$gpu/components/${name%%/*}"]=1
      ;;
    *)
      for dir in "$gpu"/components/*; do selected["$dir"]=1; done
      ;;
  esac
done
if [ "$#" -eq 0 ]; then
  for dir in "$gpu"/components/*; do selected["$dir"]=1; done
fi

# --- Steps ---

# Step 1: the config values of the region. config-builder itself makes them, as in `just config`.
# config-builder finds config/ from the current folder. uv makes its .venv in the work folder.
(
  cd "$gpu"
  UV_PROJECT_ENVIRONMENT="$work/venv" uv run \
    --quiet \
    --locked \
    --project tools/config-builder \
    python tools/config-builder/config_builder.py config \
    "clusters/$region/cluster.yaml" \
    "$work/values.yaml" \
    >/dev/null
)
yq -o json "$work/values.yaml" >"$work/config.json"

# Step 2: tflint --init gets the AWS rules plugin of .tflint.hcl.
tflint --init --config="$tflint_config"

for dir in "${!selected[@]}"; do
  echo "== $(basename "$dir")"

  # Step 3: the spec becomes a module in .spec-check/spec/.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"

  # Step 4: the lock file pins the provider of the code. A spec with no code yet has no lock file.
  if [ -f "$dir/.terraform.lock.hcl" ]; then
    cp "$dir/.terraform.lock.hcl" "$dir/.spec-check/spec/"
  fi

  # Step 5: terraform validate on the spec module.
  terraform -chdir="$dir/.spec-check/spec" init \
    -backend=false \
    -input=false \
    -no-color \
    >/dev/null
  terraform -chdir="$dir/.spec-check/spec" validate -no-color

  # Step 6: the plan-only run. A variable with no value or the wrong type, a validation block or a provider validator fails it.
  cp "$spec_plan" "$dir/.spec-check/spec/"
  terraform -chdir="$dir/.spec-check/spec" test \
    -no-color \
    -var-file="$work/config.json"

  # Step 7: tflint with the config values, after Terraform, so each variable has a value.
  # The spec has no terraform block with required_version. Only the provider block of the code reads some variables.
  tflint \
    --chdir="$dir/.spec-check/spec" \
    --config="$tflint_config" \
    --var-file="$work/config.json" \
    --disable-rule=terraform_required_version \
    --disable-rule=terraform_unused_declarations
done
