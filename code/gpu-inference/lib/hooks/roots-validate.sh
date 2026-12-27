#!/usr/bin/env bash
# Runs terraform validate in each root of accounts/, with the modules of this commit. Needs no AWS access.
set -euo pipefail

git ls-files 'accounts/*versions.tf' | while read -r file; do
  root=${file%/*}
  echo "$root"
  # -backend=false: no state, so no AWS access.
  terraform -chdir="$root" init \
    -backend=false \
    -input=false \
    -no-color \
    >/dev/null
  terraform -chdir="$root" validate -no-color
done
