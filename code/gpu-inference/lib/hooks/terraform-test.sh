#!/usr/bin/env bash
# Runs terraform test, the names check and loop B of the spec check in each component with code (#708, phase 3).
# prek runs it when the code, config/ or a check changes. Run it from the repo root. Needs no AWS access.
# Loop B: the code makes exactly the end state of spec.yaml. spec-validate.sh (loop A) checks the spec itself.
set -euo pipefail

# The project folder, from the repo root.
gpu=code/gpu-inference
# The fixed test file of loop B.
spec_vs_code=lib/hooks/check-spec/spec-vs-code.tftest.hcl
# The region of the config values. REGION selects another region.
region=${REGION:-us-east-1}
# The parts of each name (ADR 0017). region_code is empty until the first regional component.
project=$(yq .tags.Project "$gpu/config/tags.yaml")
region_code=$(yq .region_code "$gpu/config/regions/$region/region.yaml" 2>/dev/null || true)
# A temporary folder for the config values. The trap also removes the .spec-check folder of each component.
work=$(mktemp -d)
trap 'rm -rf "$work" "$gpu"/components/*/.spec-check' EXIT

# The config values of the region, for loop B. config-builder itself makes them, as in `just config`.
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

for dir in "$gpu"/components/*; do
  # A component with no code yet has only its spec (phase 2).
  if ! ls "$dir"/*.tf >/dev/null 2>&1; then
    continue
  fi
  echo "== $(basename "$dir")"

  # The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done
  terraform -chdir="$dir" init \
    -backend=false \
    -input=false \
    -no-color \
    >/dev/null
  terraform -chdir="$dir" test -no-color
  terraform -chdir="$dir" test -json -verbose |
    "$gpu/lib/hooks/check-names.py" "$(basename "$dir")" "$project" "$region_code"

  # Loop B: the spec becomes a module in .spec-check/spec/, next to the fixed test file in .spec-check/.
  # -test-directory takes only a folder inside the component.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  cp "$spec_vs_code" "$dir/.spec-check/"
  terraform -chdir="$dir" init \
    -backend=false \
    -input=false \
    -no-color \
    -test-directory=.spec-check \
    >/dev/null

  # Run "spec" applies the spec into a mock state, and run "code" plans the code against it.
  # Pass: each action in the plan of run "code" is no-op. The JSON has more than 200 MB, so jq reads it as a stream.
  if ! terraform -chdir="$dir" test \
    -json \
    -verbose \
    -test-directory=.spec-check \
    -var-file="$work/config.json" |
    jq --exit-status --null-input '
      [inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions]
      | length > 0 and all(. == ["no-op"])
    ' >/dev/null; then
    # The text output shows each difference, for example "~ noncurrent_days = 90 -> 30".
    terraform -chdir="$dir" test \
      -no-color \
      -verbose \
      -test-directory=.spec-check \
      -var-file="$work/config.json" ||
      true
    echo "$dir: the code does not make the end state of spec.yaml. Change the code, not the spec. See the plan of run \"code\" above." >&2
    exit 1
  fi
done
