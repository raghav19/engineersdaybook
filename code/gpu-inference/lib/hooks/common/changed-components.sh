#!/usr/bin/env bash
# Prints the component folder of each changed file. Each check script in this folder loops over its output.
# With no file, it prints each component. all-components.sh runs the checks with no file.
set -euo pipefail

if [ "$#" -eq 0 ]; then
  printf '%s\n' code/gpu-inference/components/*
else
  # A test file is in components/<name>/tests/.
  dirname "$@" | sed 's#/tests$##' | sort -u
fi
