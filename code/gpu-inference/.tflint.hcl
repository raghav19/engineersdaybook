# The tflint rules of the components. The prek hook terraform_tflint (prek.toml) runs tflint with this file.

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# The preset does not have these two rules.
rule "terraform_documented_variables" {
  enabled = true
}

# Each block name is in snake_case.
rule "terraform_naming_convention" {
  enabled = true
}

# tflint --init downloads it from the GitHub release.
plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
