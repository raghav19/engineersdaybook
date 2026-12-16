#!/usr/bin/env bats
# Tests lib/hooks/code-validate.sh (#708, phase 3) on a copy of the real module modules/storage/s3/.
# The script reads the code (*.tf), spec.yaml, variables.tf and inputs.tfvars.
#   - Positive case: the copy of the module passes.
#   - Negative cases: for each file, one copy gets an extra entry and one copy is empty. Each must fail, with the reason.
#     inputs.tfvars has only the empty case: the spec and the code get the same values, so another value makes no difference.
# Each break adds text or empties a file, and changes no line of the module, so a later change of the module does not break this test.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml). All paths are relative to that folder. Needs no AWS access.

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: a clean copy of the module.
# Not in /tmp: /tmp in the sandbox is noexec, and the Terraform provider must run.
setup() {
  work=$(mktemp -d -p lib/hooks/tests)
  # .terraform/ stays out, so each copy starts clean.
  cp modules/storage/s3/*.tf modules/storage/s3/spec.yaml modules/storage/s3/inputs.tfvars "$work/"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "code-validate passes the code of the module" {
  run -0 lib/hooks/code-validate.sh "$work/main.tf"
  # The script removes its generated folder.
  [ ! -d "$work/.spec-check" ]
}

# terraform_data is built into Terraform, so the extra resource works in each module.
@test "code-validate fails code with a resource that the spec does not have" {
  echo 'resource "terraform_data" "extra" {}' >"$work/extra.tf"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"terraform_data.extra will be created"* ]]
}

@test "code-validate fails empty code" {
  : >"$work/main.tf"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"will be destroyed"* ]]
}

# yq adds the resource: a second "resource:" key from echo would break the YAML.
@test "code-validate fails a spec with a resource that the code does not have" {
  yq -i '.resource.terraform_data.extra = {}' "$work/spec.yaml"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"terraform_data.extra will be destroyed"* ]]
}

@test "code-validate fails an empty spec" {
  : >"$work/spec.yaml"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"Root value must be object"* ]]
}

@test "code-validate fails a variables.tf with a second declaration of a variable" {
  echo 'variable "bucket" {}' >>"$work/variables.tf"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"Duplicate variable declaration"* ]]
}

@test "code-validate fails an empty variables.tf" {
  : >"$work/variables.tf"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"Reference to undeclared input variable"* ]]
}

@test "code-validate fails with an empty inputs.tfvars" {
  : >"$work/inputs.tfvars"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"No value for required variable"* ]]
}
