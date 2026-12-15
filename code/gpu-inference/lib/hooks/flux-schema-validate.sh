#!/usr/bin/env bash
# Checks the Kubernetes and Flux manifests of addons/, apps/ and sync/ against their schemas (#724).
# flux-schema builds each folder that has a kustomization.yaml. It checks fields, types and CEL rules.
# prek runs it when a manifest changes. Run it from the repo root. It needs the network.
set -euo pipefail
shopt -s nullglob

# --- Variables ---

# The project folder, from the repo root.
gpu=code/gpu-inference
# The schema locations and the skipped kinds.
# In lib/hooks/, so that checks.yaml treats a change of it as a check change.
config=$gpu/lib/hooks/.fluxschema.yml
# The folder of each component. The arguments replace them, for the hook test.
folders=("$gpu"/addons/*/ "$gpu"/apps/*/ "$gpu"/sync/*/)
if [ $# -gt 0 ]; then
  folders=("$@")
fi

# --- Steps ---

# Step 1: stop when there is nothing to check.
if [ ${#folders[@]} -eq 0 ]; then
  echo "No folder in addons/, apps/ or sync/."
  exit 0
fi

# Step 2: flux-schema validate on all folders. It prints each invalid object and a summary.
flux-schema validate \
  --config "$config" \
  "${folders[@]}"
