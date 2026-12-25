# The spec-vs-code test: the code must make exactly the end state of spec.yaml. lib/hooks/code-validate.sh runs it.
# Each difference between the spec and the code shows as a change in the plan of run "code".

mock_provider "aws" {}

# A mock apply of the spec. code-validate.sh makes tests/spec/ from spec.yaml and variables.tf.
run "spec" {
  command = apply
  module {
    source = "./tests/spec"
  }
  state_key = "end_state"
}

# A plan of the code of the module against the same state.
run "code" {
  command   = plan
  state_key = "end_state"
}
