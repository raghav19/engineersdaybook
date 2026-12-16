#!/usr/bin/env bash
# The spec-vs-code test: the code of each changed module makes exactly the end state of its spec.yaml (#708, phase 3).
# The spec and the code get the same values: inputs.tfvars of the module. spec-validate.sh checks the spec itself.
# prek runs it in code/gpu-inference/ with the paths of the changed files (code/gpu-inference/prek.toml). Needs no AWS access.
# usage: spec-vs-code.sh modules/<group>/<block>/<file>... | lib/hooks/<check file>...
set -euo pipefail

# --- Variables ---

# The fixed test file of the spec-vs-code test.
spec_vs_code=lib/hooks/spec-vs-code.tftest.hcl
# A temporary folder for the plan actions. The trap also removes the .spec-check folder of each module.
work=$(mktemp -d)
trap 'rm -rf "$work"; find modules -name .spec-check -prune -exec rm -rf {} +' EXIT

# --- Steps ---

# Step 1: the modules to test. The folder of each changed file is a module (ADR 0018).
# A change of a check in lib/hooks/ tests each module with a spec.
if [[ "$*" == *lib/hooks/* ]]; then
  mapfile -t modules < <(find modules -name spec.yaml -exec dirname {} \; | sort)
else
  mapfile -t modules < <(for file in "$@"; do dirname "$file"; done | sort -u)
fi

for dir in "${modules[@]}"; do
  echo "== ${dir#modules/}"

  # Step 2: the spec becomes a module in .spec-check/spec/, with the variables.tf of the contract.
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

  # Step 3: run "spec" applies the spec into a mock state, and run "code" plans the code against it.
  # jq keeps only the actions of run "code". The JSON has more than 200 MB, so jq reads it as a stream.
  # A failed run gives no actions, so step 4 fails and prints the error.
  terraform -chdir="$dir" test \
    -json \
    -verbose \
    -test-directory=.spec-check \
    -var-file=inputs.tfvars |
    jq \
      --null-input \
      '[inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions]' \
      >"$work/actions.json" ||
    true

  # Step 4: pass when there are actions and each action is no-op.
  if ! jq --exit-status 'length > 0 and all(. == ["no-op"])' "$work/actions.json" >/dev/null; then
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
