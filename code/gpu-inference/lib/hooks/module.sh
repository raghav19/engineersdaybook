#!/usr/bin/env bash
# Runs one check script in each module that has a changed file (ADR 0019).
# Usage: module.sh <script> <changed paths>. prek gives the paths, for example modules/storage/s3/spec.yaml.
set -euo pipefail

# $1 is the check script from prek.toml, for example lib/hooks/spec-validate.sh.
# prek runs this hook in code/gpu-inference/, so $PWD is that folder.
# $PWD/$1 is the full path of the script. It still works after the cd below.
script="$PWD/$1"

# The changed modules, one for each line, for example modules/storage/s3.
# The first argument is the script. Only the changed paths start with modules/.
# A module is the first three parts of a path: modules/<group>/<block>.
modules=$(printf '%s\n' "$@" | grep '^modules/' | cut -d/ -f1-3 | sort -u)

# Each module runs, also after a failed module. The exit is 1 when one module fails.
status=0
for module in $modules; do
  # The script is a new process, so its own set -e still works.
  # In "( ... ) || status=1", set -e of this subshell does not work.
  (cd "$module" && "$script") || status=1
done
exit "$status"
