#!/usr/bin/env bash
# Runs the spec-vs-code test on each module with code (#708, phase 3).
# prek runs it in code/gpu-inference/ when the check itself changes (code/gpu-inference/prek.toml). Needs no AWS access.
set -euo pipefail

# --- Variables ---

# The code files of each module. variables.tf is part of the contract, and a module in phase 2 has only variables.tf.
# .terraform/ holds the files that terraform init downloads, not code.
mapfile -t code_files < <(find modules -name '*.tf' ! -name variables.tf ! -path '*/.terraform/*' | sort)

# --- Steps ---

# Step 1: spec-vs-code.sh gets the folder of each file, the same as from prek.
lib/hooks/spec-vs-code.sh "${code_files[@]}"
