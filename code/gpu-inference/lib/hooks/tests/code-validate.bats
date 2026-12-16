#!/usr/bin/env bats
# Tests lib/hooks/code-validate.sh (#708, phase 3) with the sample module in lib/hooks/tests/sample/.
# The script must pass code that makes exactly the spec, and fail other code or a bad input, with the reason.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml). All paths are relative to that folder. Needs no AWS access.

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: a clean copy of the sample.
# Not in /tmp: /tmp in the sandbox is noexec, and the Terraform provider must run.
setup() {
  work=$(mktemp -d -p lib/hooks/tests)
  # code-validate.sh reads the code, the spec and inputs.tfvars. .terraform/ stays out, so each copy starts clean.
  # With the lock file, terraform init takes the provider from the plugin cache, not from the internet: about 3 times faster.
  cp lib/hooks/tests/sample/*.tf lib/hooks/tests/sample/spec.yaml lib/hooks/tests/sample/inputs.tfvars lib/hooks/tests/sample/.terraform.lock.hcl "$work/"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "code-validate passes code that makes the spec" {
  run -0 lib/hooks/code-validate.sh "$work/main.tf"
}

@test "code-validate fails code with another value than the spec" {
  sed -i 's/BucketOwnerEnforced/ObjectWriter/' "$work/main.tf"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  # The output shows the difference.
  [[ "$output" == *'~ object_ownership = "BucketOwnerEnforced" -> "ObjectWriter"'* ]]
}

@test "code-validate fails an input that breaks a validation block of variables.tf" {
  sed -i 's/sample-bucket/other-bucket/' "$work/inputs.tfvars"
  run -1 lib/hooks/code-validate.sh "$work/main.tf"
  [[ "$output" == *"name must start with sample-."* ]]
}
