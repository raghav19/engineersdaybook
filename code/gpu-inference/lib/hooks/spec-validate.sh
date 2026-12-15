#!/usr/bin/env bash
# terraform validate on the spec of each changed component: each key, type and reference, in Terraform JSON syntax (#708, phase 2).
# prek gives the changed files. Run it from the repo root. Needs no AWS access.
set -euo pipefail

hooks=code/gpu-inference/lib/hooks
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for dir in $("$hooks/common/changed-components.sh" "$@"); do
  echo "== $(basename "$dir")"
  spec=$work/$(basename "$dir")
  "$hooks/common/spec-module.sh" "$dir" "$spec"
  # init links the provider from TF_PLUGIN_CACHE_DIR. -backend=false: no AWS access.
  terraform -chdir="$spec" init -backend=false -input=false -no-color >/dev/null
  terraform -chdir="$spec" validate -no-color
done
