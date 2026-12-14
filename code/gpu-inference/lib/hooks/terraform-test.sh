#!/usr/bin/env bash
# Runs the spec check, terraform test and the names check for each component that the changed files touch.
# prek gives the changed files as arguments. Run it from the repo root. Needs no AWS access.
# Loop A: the spec is valid. Loop B: the code makes exactly the end state of the spec (#708).
set -euo pipefail

gpu=code/gpu-inference
hooks=$gpu/lib/hooks
config=$gpu/config
work=$(mktemp -d)
spec_checks=()
trap 'rm -rf "$work" "${spec_checks[@]}"' EXIT

# The parts of each name (ADR 0017). region_code is empty until the first regional component.
project=$(yq .tags.Project "$config/tags.yaml")
region=${REGION:-us-east-1}
region_code=$(yq .region_code "$config/regions/$region/region.yaml" 2>/dev/null || true)

# The steps of each component: "spec" (only spec.yaml changed) or "code" (a .tf or .tftest.hcl file changed).
# A change of config/ or of a check gives each component its steps from the files on disk.
declare -A steps
all=false
for file in "$@"; do
  case $file in
    "$gpu"/components/*/spec.yaml)
      name=${file#"$gpu"/components/}
      name=${name%%/*}
      steps[$name]=${steps[$name]:-spec}
      ;;
    "$gpu"/components/*)
      name=${file#"$gpu"/components/}
      name=${name%%/*}
      steps[$name]=code
      ;;
    *) all=true ;;
  esac
done
if [ "$all" = true ]; then
  for dir in "$gpu"/components/*/; do
    steps[$(basename "$dir")]=code
  done
fi

# Loop A: terraform validate checks each key, type and reference of the spec, as Terraform JSON.
spec_is_valid() {
  local dir=$1
  mkdir -p "$dir/.spec-check/spec"
  spec_checks+=("$dir/.spec-check")
  # git ignores the folder, so the hooks do not check it as a new file.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  if [ -f "$dir/.terraform.lock.hcl" ]; then
    cp "$dir/.terraform.lock.hcl" "$dir/.spec-check/spec/"
  fi
  terraform -chdir="$dir/.spec-check/spec" init -backend=false -input=false -no-color >/dev/null
  terraform -chdir="$dir/.spec-check/spec" validate -no-color
}

# Loop B: run "spec" applies the spec into a mock state, and run "code" plans the code against it.
# Each change in the plan of run "code" is a difference between the spec and the code.
code_makes_spec() {
  local dir=$1 values=$2
  cp lib/hooks/check-spec/spec-vs-code.tftest.hcl "$dir/.spec-check/"
  terraform -chdir="$dir" init -backend=false -input=false -no-color -test-directory=.spec-check >/dev/null
  # The -verbose JSON holds the provider schemas (more than 200 MB). jq reads it as a stream and keeps only the actions.
  if ! terraform -chdir="$dir" test -json -verbose -test-directory=.spec-check -var-file="$values" |
    jq -en '[inputs | select(.type == "test_plan" and ."@testrun" == "code") | .test_plan.resource_changes[].change.actions] | length > 0 and all(. == ["no-op"])' >/dev/null; then
    # The text output shows each difference, for example "~ noncurrent_days = 90 -> 30".
    terraform -chdir="$dir" test -no-color -verbose -test-directory=.spec-check -var-file="$values" || true
    echo "$dir: the code does not make the end state of spec.yaml. Change the code, not the spec. See the plan of run \"code\" above." >&2
    exit 1
  fi
}

# The config values of the region, from config-builder itself (#708). uv makes its .venv in the work folder.
# config-builder finds config/ from the current folder, as in `just config`.
config_values() {
  (cd "$gpu" && UV_PROJECT_ENVIRONMENT="$work/venv" uv run --quiet --locked --project tools/config-builder \
    python tools/config-builder/config_builder.py config "clusters/$region/cluster.yaml" "$work/values.yaml" >/dev/null)
  yq -o json "$work/values.yaml" >"$work/config.json"
}

for name in "${!steps[@]}"; do
  dir=$gpu/components/$name
  [ -d "$dir" ] || continue
  echo "== $name"

  spec_is_valid "$dir"

  # Phase 2: a spec with no code, or a change of only the spec, stops after loop A.
  if [ "${steps[$name]}" = spec ] || ! compgen -G "$dir/*.tf" >/dev/null; then
    continue
  fi

  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done

  terraform -chdir="$dir" init -backend=false -input=false >/dev/null
  terraform -chdir="$dir" test -no-color
  terraform -chdir="$dir" test -json -verbose | "$hooks/check-names.py" "$name" "$project" "$region_code"

  [ -f "$work/config.json" ] || config_values
  code_makes_spec "$dir" "$work/config.json"
done
