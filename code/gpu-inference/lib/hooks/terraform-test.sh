#!/usr/bin/env bash
# Runs terraform test, the names check, the spec-vs-code test and tflint in each component with code (#708, phase 3).
# The spec-vs-code test: the code makes exactly the end state of spec.yaml. spec-validate.sh checks the spec itself.
# prek runs it when the code, config/ or a check changes, and gives the changed files. Run it from the repo root. Needs no AWS access.
# With no file, it checks each component.
set -euo pipefail

# --- Variables ---

# The project folder, from the repo root.
gpu=code/gpu-inference
# The fixed test file of the spec-vs-code test.
spec_vs_code=lib/hooks/check-spec/spec-vs-code.tftest.hcl
# The tflint rules. tflint --chdir needs a full path.
tflint_config=$PWD/$gpu/.tflint.hcl
# The region of the config values. REGION selects another region.
region=${REGION:-us-east-1}
# The parts of each name (ADR 0017). region_code is empty until the first regional component.
project=$(yq .tags.Project "$gpu/config/tags.yaml")
region_code=$(yq .region_code "$gpu/config/regions/$region/region.yaml" 2>/dev/null || true)
# A temporary folder for the config values and the plan actions. The trap also removes the .spec-check folder of each component.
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

# tflint --init gets the AWS rules plugin of .tflint.hcl. Step 8 uses it.
tflint --init --config="$tflint_config"

for dir in "${!selected[@]}"; do
  # Step 2: skip a component with no code yet. It has only its spec (phase 2).
  if ! ls "$dir"/*.tf >/dev/null 2>&1; then
    continue
  fi
  echo "== $(basename "$dir")"

  # Step 3: each test has a mock_provider. The sandbox can reach AWS, so a test with no mock can create real resources.
  for file in "$dir"/tests/*.tftest.hcl; do
    grep -q '^mock_provider' "$file" || { echo "$file has no mock_provider." >&2; exit 1; }
  done

  # Step 4: the tests in tests/, then the names check on their plans.
  terraform -chdir="$dir" init \
    -backend=false \
    -input=false \
    -no-color \
    >/dev/null
  terraform -chdir="$dir" test -no-color
  terraform -chdir="$dir" test -json -verbose |
    "$gpu/lib/hooks/check-names.py" "$(basename "$dir")" "$project" "$region_code"

  # Step 5: the spec becomes a module in .spec-check/spec/, next to the fixed test file in .spec-check/.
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

  # Step 6: run "spec" applies the spec into a mock state, and run "code" plans the code against it.
  # jq keeps only the actions of run "code". The JSON has more than 200 MB, so jq reads it as a stream.
  # A failed run gives no actions, so step 7 fails and prints the error.
  terraform -chdir="$dir" test \
    -json \
    -verbose \
    -test-directory=.spec-check \
    -var-file="$work/config.json" |
    jq \
      --null-input \
      '[inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions]' \
      >"$work/actions.json" ||
    true

  # Step 7: pass when there are actions and each action is no-op.
  if ! jq --exit-status 'length > 0 and all(. == ["no-op"])' "$work/actions.json" >/dev/null; then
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

  # Step 8: tflint with the config values, after Terraform, so each variable has a value.
  tflint \
    --chdir="$dir" \
    --config="$tflint_config" \
    --var-file="$work/config.json"
done
