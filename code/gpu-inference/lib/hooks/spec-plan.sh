#!/usr/bin/env bash
# A plan-only run of the spec of each changed component, with the config values (#708, phase 2).
# A variable with no value or the wrong type, a validation block or a provider validator fails it.
# prek gives the changed files. Run it from the repo root. Needs no AWS access.
set -euo pipefail

hooks=code/gpu-inference/lib/hooks
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

"$hooks/common/config-json.sh" "$work/config.json"
for dir in $("$hooks/common/changed-components.sh" "$@"); do
  echo "== $(basename "$dir")"
  spec=$work/$(basename "$dir")
  "$hooks/common/spec-module.sh" "$dir" "$spec"
  cp lib/hooks/check-spec/spec-plan.tftest.hcl "$spec/"
  terraform -chdir="$spec" init -backend=false -input=false -no-color >/dev/null
  terraform -chdir="$spec" test -no-color -var-file="$work/config.json"
done
