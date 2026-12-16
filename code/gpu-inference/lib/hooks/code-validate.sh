#!/usr/bin/env bash
# The spec-vs-code test: the code of each changed module makes exactly the end state of its spec.yaml (#708, phase 3).
# The spec and the code get the same values: inputs.tfvars of the module. spec-validate.sh checks the spec itself.
# prek runs it in code/gpu-inference/ with the paths of the changed files (code/gpu-inference/prek.toml). Needs no AWS access.
# usage: code-validate.sh modules/<group>/<block>/<file>.tf...
set -euo pipefail

# --- Variables ---

# The fixed test file of the spec-vs-code test.
spec_vs_code=lib/hooks/spec-vs-code.tftest.hcl

# The modules to test. The folder of each changed file is a module (ADR 0018). sort -u: a module with two changed files runs one time.
mapfile -t modules < <(for file in "$@"; do dirname "$file"; done | sort -u)

# At the end, also after a failure, remove the generated .spec-check folder of each module.
trap 'for dir in "${modules[@]}"; do rm -rf "$dir/.spec-check"; done' EXIT

# --- Steps ---

for dir in "${modules[@]}"; do
  echo "== ${dir#modules/}"

  # Step 1: the spec becomes a module in .spec-check/spec/, with the variables.tf of the contract.
  # The fixed test file goes in .spec-check/. -test-directory takes only a folder inside the module.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  cp "$dir/variables.tf" "$dir/.spec-check/spec/"
  cp "$spec_vs_code" "$dir/.spec-check/"
  terraform -chdir="$dir" init \
    -backend=false \
    -input=false \
    -no-color \
    -test-directory=.spec-check \
    >/dev/null

  # Step 2: run "spec" applies the spec into a mock state, and run "code" plans the code against it.
  # A failed run writes no plan of run "code", so step 4 fails and prints the error. "|| true" lets the script go on to step 4.
  terraform -chdir="$dir" test \
    -json \
    -verbose \
    -test-directory=.spec-check \
    -var-file=inputs.tfvars \
    >"$dir/.spec-check/test.json" ||
    true

  # Step 3: keep only the actions of run "code", for example ["no-op"] or ["update"].
  # The JSON has many lines with one object each, so jq reads it with --null-input and inputs.
  jq \
    --null-input \
    '[inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions]' \
    "$dir/.spec-check/test.json" \
    >"$dir/.spec-check/actions.json"

  # Step 4: pass when there are actions and each action is no-op.
  if ! jq --exit-status 'length > 0 and all(. == ["no-op"])' "$dir/.spec-check/actions.json" >/dev/null; then
    # The text output shows each difference, for example "~ noncurrent_days = 90 -> 30".
    terraform -chdir="$dir" test \
      -no-color \
      -verbose \
      -test-directory=.spec-check \
      -var-file=inputs.tfvars ||
      true
    echo "$dir: the code does not make the end state of spec.yaml. Change the code, not the spec. See the plan of run \"code\" above." >&2
    exit 1
  fi
done
