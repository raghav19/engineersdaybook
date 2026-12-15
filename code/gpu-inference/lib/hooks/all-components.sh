#!/usr/bin/env bash
# Runs each check on each component. prek runs it when config/, a check script or a shared check file changes: those can change each component.
# Run it from the repo root. Needs no AWS access.
set -euo pipefail

hooks=code/gpu-inference/lib/hooks
for check in spec-validate spec-plan spec-tflint code-test spec-vs-code code-tflint; do
  echo "=== $check"
  "$hooks/$check.sh"
done
