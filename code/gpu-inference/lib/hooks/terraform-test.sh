#!/usr/bin/env bash
# Runs the spec check, terraform test and the names check for each component that the changed files touch.
# prek gives the changed files as arguments. Run it from the repo root. Needs no AWS access.
# Loop A: the spec is valid. Loop B: the code makes exactly the end state of the spec (#708).
set -euo pipefail

gpu=code/gpu-inference
work=$(mktemp -d)
trap 'rm -rf "$work" "$gpu"/components/*/.spec-check' EXIT

# The parts of each name (ADR 0017). region_code is empty until the first regional component.
project=$(yq .tags.Project "$gpu/config/tags.yaml")
region=${REGION:-us-east-1}
region_code=$(yq .region_code "$gpu/config/regions/$region/region.yaml" 2>/dev/null || true)

# The config values of the region, from config-builder itself, as in `just config`. uv makes its .venv in the work folder.
(cd "$gpu" && UV_PROJECT_ENVIRONMENT="$work/venv" uv run --quiet --locked --project tools/config-builder \
  python tools/config-builder/config_builder.py config "clusters/$region/cluster.yaml" "$work/values.yaml" >/dev/null)
yq -o json "$work/values.yaml" >"$work/config.json"

# A changed file outside components/ (config/ or a check) runs the steps of each component.
outside=$(printf '%s\n' "$@" | grep -v "^$gpu/components/" || true)

for dir in "$gpu"/components/*; do
  mine=$(printf '%s\n' "$@" | grep "^$dir/" || true)
  [ -n "$outside$mine" ] || continue
  echo "== $(basename "$dir")"

  # Loop A: terraform validate checks each key, type and reference of the spec, as Terraform JSON.
  mkdir -p "$dir/.spec-check/spec"
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  if [ -f "$dir/.terraform.lock.hcl" ]; then cp "$dir/.terraform.lock.hcl" "$dir/.spec-check/spec/"; fi
  terraform -chdir="$dir/.spec-check/spec" init -backend=false -input=false -no-color >/dev/null
  terraform -chdir="$dir/.spec-check/spec" validate -no-color

  # Phase 2 stops here: only spec.yaml changed, or the component has no code yet.
  if [ -z "$outside" ] && [ "$mine" = "$dir/spec.yaml" ]; then continue; fi
  if ! compgen -G "$dir/*.tf" >/dev/null; then continue; fi

  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done
  terraform -chdir="$dir" init -backend=false -input=false -no-color >/dev/null
  terraform -chdir="$dir" test -no-color
  terraform -chdir="$dir" test -json -verbose | "$gpu/lib/hooks/check-names.py" "$(basename "$dir")" "$project" "$region_code"

  # Loop B: run "spec" applies the spec into a mock state, and run "code" plans the code against it.
  # Pass: each action in the plan of run "code" is no-op. jq reads the JSON (more than 200 MB) as a stream.
  cp lib/hooks/check-spec/spec-vs-code.tftest.hcl "$dir/.spec-check/"
  terraform -chdir="$dir" init -backend=false -input=false -no-color -test-directory=.spec-check >/dev/null
  if ! terraform -chdir="$dir" test -json -verbose -test-directory=.spec-check -var-file="$work/config.json" |
    jq -en '[inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions] | length > 0 and all(. == ["no-op"])' >/dev/null; then
    # The text output shows each difference, for example "~ noncurrent_days = 90 -> 30".
    terraform -chdir="$dir" test -no-color -verbose -test-directory=.spec-check -var-file="$work/config.json" || true
    echo "$dir: the code does not make the end state of spec.yaml. Change the code, not the spec. See the plan of run \"code\" above." >&2
    exit 1
  fi
done
