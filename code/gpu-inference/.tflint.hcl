# The tflint rules of the components. The recipe tf-lint of ../justfile runs tflint with this file.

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
