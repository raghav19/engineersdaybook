# The plan-only run of the spec: each variable has a value of the right type, and the validation blocks and the provider validators pass.
# spec-validate.sh copies this file into components/<name>/.spec-check/spec/, next to spec.tf.json, and gives the config values with -var-file.
# It is the run "spec" of spec-vs-code.tftest.hcl with command = plan. The spec is the root module here, so the run has no module block.

mock_provider "aws" {}

run "spec" {
  command = plan
}
