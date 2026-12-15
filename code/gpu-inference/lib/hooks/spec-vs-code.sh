#!/usr/bin/env bash
# The spec-vs-code test of each changed component: the code makes exactly the end state of spec.yaml (#708, phase 3).
# prek gives the changed files. Run it from the repo root. Needs no AWS access.
set -euo pipefail

hooks=code/gpu-inference/lib/hooks
# Terraform keeps its init files in the temp folder, so two hooks do not share a .terraform folder.
work=$(mktemp -d)
trap 'rm -rf "$work" code/gpu-inference/components/*/.spec-check' EXIT
export TF_DATA_DIR=$work/terraform

"$hooks/common/config-json.sh" "$work/config.json"
for dir in $("$hooks/common/changed-components.sh" "$@"); do
  # A component with no code yet has only its spec (phase 2).
  ls "$dir"/*.tf >/dev/null 2>&1 || continue
  echo "== $(basename "$dir")"

  # The spec module and the fixed test file go in .spec-check/. -test-directory takes only a folder inside the component.
  "$hooks/common/spec-module.sh" "$dir" "$dir/.spec-check/spec"
  # git ignores each file in .spec-check/, so the edit hook and the stop hook do not check them as new files.
  echo '*' >"$dir/.spec-check/.gitignore"
  cp lib/hooks/check-spec/spec-vs-code.tftest.hcl "$dir/.spec-check/"
  terraform -chdir="$dir" init -backend=false -input=false -no-color -test-directory=.spec-check >/dev/null

  # Run "spec" applies the spec into a mock state, and run "code" plans the code against it.
  # jq keeps only the actions of run "code". The JSON has more than 200 MB, so jq reads it as a stream.
  # A failed run gives no actions, so the next step fails and prints the error.
  terraform -chdir="$dir" test -json -verbose -test-directory=.spec-check -var-file="$work/config.json" |
    jq --null-input '[inputs | select(."@testrun" == "code") | .test_plan.resource_changes[]?.change.actions]' \
      >"$work/actions.json" ||
    true

  # Pass when there are actions and each action is no-op.
  if ! jq --exit-status 'length > 0 and all(. == ["no-op"])' "$work/actions.json" >/dev/null; then
    # The text output shows each difference, for example "~ noncurrent_days = 90 -> 30".
    terraform -chdir="$dir" test -no-color -verbose -test-directory=.spec-check -var-file="$work/config.json" || true
    echo "$dir: the code does not make the end state of spec.yaml. Change the code, not the spec. See the plan of run \"code\" above." >&2
    exit 1
  fi
done
