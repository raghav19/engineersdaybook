# The spec-vs-code test: the code must make exactly the end state of spec.yaml.
# terraform-test.sh (next to this file) copies it into modules/<module>/.spec-check/, next to the spec module in .spec-check/spec/.
# Run "spec" applies the spec into a mock state. Run "code" plans the code against the same state.
# Each difference between the spec and the code shows as a change in the plan of run "code".

mock_provider "aws" {}

run "spec" {
  command = apply
  module {
    source = "./.spec-check/spec"
  }
  state_key = "end_state"
}

run "code" {
  command   = plan
  state_key = "end_state"
}
