#!/usr/bin/env bash
# Runs terraform test, the names check and the spec-vs-code test in each module with code (#708, phase 3).
# The spec-vs-code test: the code makes exactly the end state of spec.yaml. spec-validate.sh checks the spec itself.
# prek runs it when the code, a test or a check changes. Run it from the repo root. Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The project folder, from the repo root.
gpu=code/gpu-inference
# The fixed test file of the spec-vs-code test.
spec_vs_code=lib/hooks/check-spec/spec-vs-code.tftest.hcl
# Each folder in modules/ with a spec.yaml is a module, at any depth (ADR 0018).
mapfile -t modules < <(find "$gpu/modules" -name spec.yaml -exec dirname {} \; | sort)
# A temporary folder for the test values and the plan actions. The trap also removes the .spec-check folder of each module.
work=$(mktemp -d)
trap 'rm -rf "$work"; find "$gpu/modules" -name .spec-check -prune -exec rm -rf {} +' EXIT

# --- Steps ---

# Step 1: the name prefixes (ADR 0017): <project>-<account> and <project>-<env>, from the folders of the roots.
# The Project tag of each root is the name of the project folder.
prefixes=()
for scope in "$gpu"/accounts/* "$gpu"/accounts/*/envs/*; do
  # A pattern with no match stays as text, so keep only real folders.
  if [ -d "$scope" ]; then
    prefixes+=("$(basename "$gpu")-$(basename "$scope")")
  fi
done

for dir in "${modules[@]}"; do
  # Step 2: skip a module with no code yet. It has only its spec (phase 2).
  if ! ls "$dir"/*.tf >/dev/null 2>&1; then
    continue
  fi
  module=${dir#"$gpu"/modules/}
  echo "== $module"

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
    "$gpu/lib/hooks/check-names.py" "$module" "${prefixes[@]}"

  # Step 5: the spec becomes a module in .spec-check/spec/, next to the fixed test file in .spec-check/.
  # -test-directory takes only a folder inside the component.
  mkdir -p "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  yq -o json "$dir/spec.yaml" >"$dir/.spec-check/spec/spec.tf.json"
  cp "$spec_vs_code" "$dir/.spec-check/"
  # The spec and the code get the same input values: the variables block of the first test file.
  tests=("$dir"/tests/*.tftest.hcl)
  yq -p hcl -o json '.variables // {}' "${tests[0]}" >"$work/variables.json"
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
    -var-file="$work/variables.json" |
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
      -var-file="$work/variables.json" ||
      true
    echo "$dir: the code does not make the end state of spec.yaml. Change the code, not the spec. See the plan of run \"code\" above." >&2
    exit 1
  fi
done
