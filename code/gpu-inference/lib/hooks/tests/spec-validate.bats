#!/usr/bin/env bats
# Tests lib/hooks/spec-validate.sh (#708, phase 2) on a copy of the real module modules/storage/s3/.
# The script must pass the spec of the module, and fail a broken copy with the error of Terraform.
# Each break adds text and changes no line of the module, so a later change of the module does not break this test.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml). All paths are relative to that folder. Needs no AWS access.

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: a clean copy of the module.
# Not in /tmp: /tmp in the sandbox is noexec, and the Terraform provider must run.
setup() {
  work=$(mktemp -d -p lib/hooks/tests)
  # spec-validate.sh reads only these two files of a module.
  cp modules/storage/s3/spec.yaml modules/storage/s3/variables.tf "$work/"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "spec-validate passes the spec of the module" {
  run -0 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Success! The configuration is valid."* ]]
}

@test "spec-validate fails a spec with an unknown key" {
  echo 'unknown_block: {}' >>"$work/spec.yaml"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *'"unknown_block"'* ]]
}

# This case proves that spec-validate.sh reads variables.tf: no module declares var.not_declared.
@test "spec-validate fails a spec that uses an undeclared variable" {
  # shellcheck disable=SC2016 # ${var.not_declared} is Terraform text for the spec, not a shell variable.
  echo 'output: {probe: {value: "${var.not_declared}"}}' >>"$work/spec.yaml"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Reference to undeclared input variable"* ]]
}
