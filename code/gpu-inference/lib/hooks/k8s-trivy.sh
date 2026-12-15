#!/usr/bin/env bash
# Scans the Kubernetes manifests for security gaps: kustomize build, then trivy config (#724).
# Docs: https://github.com/aquasecurity/trivy/blob/v0.77.0/docs/guide/coverage/iac/kubernetes.md
# Usage: k8s-trivy.sh <folder>... Run it from the repo root. Needs no network.
set -euo pipefail

# --- Variables ---

# The folders to scan. A folder that does not exist gives no manifests.
folders=("$@")
# All trivy ignores of the project are in one file. The hook test sets its own file.
ignorefile=${TRIVY_IGNOREFILE:-code/gpu-inference/.trivyignore}
# The rendered manifests. The trap removes them.
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# --- Steps ---

# Step 1: find each kustomization.yaml below the folders.
# shortcut: a kind Component folder cannot build alone. Skip it when the first one comes.
shopt -s globstar nullglob
kustomizations=()
for folder in "${folders[@]}"; do
  kustomizations+=("$folder"/**/kustomization.yaml)
done

# Step 2: render each folder, as Flux does. trivy reads a patch file as a full object.
# shortcut: trivy sees a HelmRelease, not its chart. Render the charts when an addon uses one.
for file in "${kustomizations[@]}"; do
  dir=$(dirname "$file")
  mkdir -p "$out/$dir"
  kustomize build "$dir" >"$out/$dir/rendered.yaml"
done

# Step 3: scan the rendered output. Each finding fails. The checks come from the binary: no network.
trivy config "$out" \
  --misconfig-scanners=kubernetes \
  --exit-code=1 \
  --skip-check-update \
  --skip-version-check \
  --disable-telemetry \
  --ignorefile="$ignorefile"
