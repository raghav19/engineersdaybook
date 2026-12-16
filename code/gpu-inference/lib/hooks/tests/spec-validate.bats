#!/usr/bin/env bats
# Tests lib/hooks/spec-validate.sh (#708, phase 2) with the sample module in lib/hooks/tests/sample/.
# The script must pass a good spec and fail a bad spec, with the error of Terraform.
# prek runs it in code/gpu-inference/ (code/gpu-inference/prek.toml). All paths are relative to that folder. Needs no AWS access.

# "run -0" and "run -1" check the exit code. bats knows them from version 1.5.0.
bats_require_minimum_version 1.5.0

# Before each test: a clean copy of the sample.
# Not in /tmp: /tmp in the sandbox is noexec, and the Terraform provider must run.
setup() {
  work=$(mktemp -d -p lib/hooks/tests)
  # spec-validate.sh reads only these files of a module.
  # With the lock file, terraform init takes the provider from the plugin cache, not from the internet: about 3 times faster.
  cp lib/hooks/tests/sample/spec.yaml lib/hooks/tests/sample/variables.tf lib/hooks/tests/sample/.terraform.lock.hcl "$work/"
}

# After each test, also after a failed test.
teardown() {
  rm -rf "$work"
}

@test "spec-validate passes the good sample" {
  run -0 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Success! The configuration is valid."* ]]
}

@test "spec-validate fails a spec with an unknown argument" {
  sed -i 's/object_ownership:/object_owner:/' "$work/spec.yaml"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *'No argument or block type is named "object_owner".'* ]]
}

# This case proves that spec-validate.sh reads variables.tf: it declares only var.name.
@test "spec-validate fails a spec that uses an undeclared variable" {
  sed -i 's/var.name/var.other/' "$work/spec.yaml"
  run -1 lib/hooks/spec-validate.sh "$work/spec.yaml"
  [[ "$output" == *"Reference to undeclared input variable"* ]]
}
