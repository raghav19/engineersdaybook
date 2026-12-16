#!/usr/bin/env bats
# Tests lib/hooks/spec-validate.sh (#708, phase 2) on a copy of the real module modules/storage/s3/.
# The script reads spec.yaml and variables.tf.
#   - Positive case: the copy of the module passes.
#   - Negative cases: for each of the two files, one copy gets an extra entry and one copy is empty. Each must fail, with the error of Terraform.
# Each break adds text or empties a file, and changes no line of the module, so a later change of the module does not break this test.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml). All paths are relative to that folder. Needs no AWS access.

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: a clean copy of the module.
# Not in /tmp: /tmp in the sandbox is noexec, and the Terraform provider must run.
setup() {
  work=$(mktemp -d -p lib/hooks/tests)
  cp modules/storage/s3/spec.yaml modules/storage/s3/variables.tf "$work/"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "spec-validate passes the spec of the module" {
  run -0 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Success! The configuration is valid."* ]]
  # The script removes its generated folder.
  [ ! -d "$work/.spec-check" ]
}

@test "spec-validate fails a spec with an unknown key" {
  echo 'unknown_block: {}' >>"$work/spec.yaml"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *'"unknown_block"'* ]]
}

@test "spec-validate fails an empty spec" {
  : >"$work/spec.yaml"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Root value must be object"* ]]
}

@test "spec-validate fails a variables.tf with a second declaration of a variable" {
  echo 'variable "bucket" {}' >>"$work/variables.tf"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Duplicate variable declaration"* ]]
}

@test "spec-validate fails an empty variables.tf" {
  : >"$work/variables.tf"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Reference to undeclared input variable"* ]]
}
