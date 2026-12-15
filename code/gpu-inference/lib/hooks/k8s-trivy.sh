#!/usr/bin/env bash
# Scans each changed Kubernetes manifest for security gaps with trivy config (#724).
# Docs: https://github.com/aquasecurity/trivy/blob/v0.77.0/docs/guide/coverage/iac/kubernetes.md
# Usage: k8s-trivy.sh <file>... prek gives the changed files. Run it from the repo root. Needs no network.
set -euo pipefail

# --- Variables ---

# The changed manifests. prek skips kustomization.yaml and the overlay patches: a patch is not a full object.
files=("$@")
# All trivy ignores of the project are in one file.
ignorefile=code/gpu-inference/.trivyignore
# 1 when a file has a finding.
failed=0

# --- Steps ---

# Step 1: scan each file. trivy config takes one target for each call. Each finding fails.
for file in "${files[@]}"; do
  trivy config "$file" \
    --misconfig-scanners=kubernetes \
    --exit-code=1 \
    --skip-check-update \
    --skip-version-check \
    --disable-telemetry \
    --ignorefile="$ignorefile" || failed=1
done

exit "$failed"
