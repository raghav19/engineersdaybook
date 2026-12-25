# The mock plan of spec.yaml alone, for the review (ADR 0019). lib/hooks/spec-validate.sh runs it.
# Docs: https://developer.hashicorp.com/terraform/language/tests/mocking

mock_provider "aws" {}

run "spec" {
  command = plan
  # spec-validate.sh makes tests/spec/ from spec.yaml and variables.tf.
  module {
    source = "./tests/spec"
  }
}
