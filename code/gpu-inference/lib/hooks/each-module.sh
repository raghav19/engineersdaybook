#!/usr/bin/env bash
# Runs one check script in each module that has a changed file (ADR 0019).
# Usage: each-module.sh <script> <changed paths>. prek gives the paths, for example modules/storage/s3/spec.yaml.
set -euo pipefail

# The script runs in the module folder, so its path must not depend on the current folder.
script="$PWD/$1"
shift

# A module is the first three parts of a path: modules/<group>/<block>.
# Each module runs, also after a failed module. The exit is 1 when one module fails.
status=0
for module in $(printf '%s\n' "$@" | cut -d/ -f1-3 | sort -u); do
  # A new process, so set -e works in the script. In "( ... ) || status=1", set -e does not work.
  (cd "$module" && "$script") || status=1
done
exit "$status"
