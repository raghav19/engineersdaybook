#!/usr/bin/env bats
# Tests lib/hooks/code-validate.sh (#708, phase 3) on a copy of the real module modules/storage/s3/.
# The script must pass the code of the module, and fail a broken copy with the reason.
# Each break adds a file or empties a file, and changes no line of the module, so a later change of the module does not break this test.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml). All paths are relative to that folder. Needs no AWS access.

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: a clean copy of the module.
# Not in /tmp: /tmp in the sandbox is noexec, and the Terraform provider must run.
setup() {
  work=$(mktemp -d -p lib/hooks/tests)
  # code-validate.sh reads the code, the spec and inputs.tfvars. .terraform/ stays out, so each copy starts clean.
  cp modules/storage/s3/*.tf modules/storage/s3/spec.yaml modules/storage/s3/inputs.tfvars "$work/"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "code-validate passes the code of the module" {
  run -0 lib/hooks/code-validate.sh "$work/main.tf"
}

@test "code-validate fails code with a resource that the spec does not have" {
  # terraform_data is built into Terraform, so this works in each module.
  echo 'resource "terraform_data" "extra" {}' >"$work/extra.tf"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  # The output shows the difference.
  [[ "$output" == *"terraform_data.extra will be created"* ]]
}

# This case proves that code-validate.sh gives inputs.tfvars to the spec and the code.
@test "code-validate fails with no input values" {
  : >"$work/inputs.tfvars"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"No value for required variable"* ]]
}
