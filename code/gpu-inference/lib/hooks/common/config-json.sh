#!/usr/bin/env bash
# Writes the config values of the region as JSON to the file $1 (a full path), as `just config` does.
# config-builder takes about 0.2 s, so each check makes its own copy. REGION selects another region.
set -euo pipefail

out=$1
# config-builder finds config/ from the current folder. uv makes its .venv next to the output.
(
  cd code/gpu-inference
  UV_PROJECT_ENVIRONMENT="$(dirname "$out")/venv" uv run \
    --quiet \
    --locked \
    --project tools/config-builder \
    python tools/config-builder/config_builder.py config \
    "clusters/${REGION:-us-east-1}/cluster.yaml" \
    "$out.yaml" \
    >/dev/null
)
yq -o json "$out.yaml" >"$out"
