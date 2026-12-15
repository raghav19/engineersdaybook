# The tflint rules of the components. lib/hooks/spec-validate.sh (the spec) and lib/hooks/terraform-test.sh (the code) run tflint with this file.

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# tflint --init downloads it from the GitHub release.
plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
