#!/usr/bin/env bash
# Checks that the callers of the modules still work: runs terraform validate in each root of accounts/. Needs no AWS access.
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
