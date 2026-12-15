#!/usr/bin/env bash
# tflint on the code of each changed component, with the config values (#708, phase 3).
# prek gives the changed files. Run it from the repo root. Needs no AWS access.
set -euo pipefail

hooks=code/gpu-inference/lib/hooks
# tflint --chdir needs a full path.
tflint_config=$PWD/code/gpu-inference/.tflint.hcl
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# The tflint plugin opens a Unix socket in TMPDIR. The sandbox allows sockets only in PLUGIN_UNIX_SOCKET_DIR. CI does not set it.
export TMPDIR=${PLUGIN_UNIX_SOCKET_DIR:-${TMPDIR:-/tmp}}

"$hooks/common/config-json.sh" "$work/config.json"
# tflint --init gets the AWS rules plugin into TFLINT_PLUGIN_DIR once.
tflint --init --config="$tflint_config" >/dev/null
for dir in $("$hooks/common/changed-components.sh" "$@"); do
  # A component with no code yet has only its spec (phase 2).
  ls "$dir"/*.tf >/dev/null 2>&1 || continue
  echo "== $(basename "$dir")"
  tflint --chdir="$dir" --config="$tflint_config" --var-file="$work/config.json"
done
