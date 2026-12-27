---
status: accepted
---

# The mock plan of the spec in the review

The owner approves `spec.yaml` before the code exists. A YAML end state is easy to read, but it does not show what Terraform will build from it with real input values. So the review also shows a mock plan of the spec. The same mock tests check each commit through prek and CI. The tracking issue is [#798](https://github.com/raghav19/engineersdaybook/issues/798).

## Decision

- **The tests live in the module.** `modules/<group>/<block>/tests/` is the default folder of `terraform test`. It holds the committed test files and the test values. `'*/tests/*'` is a check file in `.github/workflows/checks.yaml`, so a code PR cannot change them.

  | File | What it does | Script |
  |---|---|---|
  | `tests/terraform.tfvars` | one good set of input values for the tests | none: `terraform test` loads it |
  | `tests/spec-review.tftest.hcl` | one run `spec`: a mock plan of the spec | `spec-validate.sh` |
  | `tests/spec-change.tftest.hcl` | a mock apply of the spec of `main`, then a plan of the spec of the PR against that state | `spec-validate.sh` |
  | `tests/spec-vs-code.tftest.hcl` | a mock apply of the spec, then a plan of the code against that state | `code-validate.sh` |

- **The scripts make the spec module on each run.** Terraform cannot read YAML as code. The scripts write `tests/spec/spec.tf.json` with `yq`, copy `variables.tf`, and remove `tests/spec/` at the end. Git ignores it.
- **`spec-validate` also makes the base module.** The base commit is `$BASE`, or `git merge-base origin/main HEAD` when `BASE` is not set. CI `checks` sets `BASE`. The script writes `tests/base/` from `spec.yaml` and `variables.tf` of the base commit, and removes it at the end. `terraform init` reads all test files, so the two scripts make `tests/base/` also when it stays empty.
- **`tests/terraform.tfvars` holds only fake or public values.** It is a test fixture, not the values of an environment. Each root gives the real values ([ADR 0018](0018-values-in-terraform-roots-and-kustomize-overlays.md)). A secret gets a fake value, for example `mock-not-a-secret`. An IP address is a documentation address, for example `203.0.113.10/32`. The API keys never reach Terraform, and your IP comes only as `TF_VAR_client_ip` at `just up` ([ADR 0016](0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)). The [Terraform docs](https://developer.hashicorp.com/terraform/language/tests) say that `terraform test` loads `terraform.tfvars` in the test folder, and that its values apply only to the tests.
- **`spec-validate` runs the mock plan.** After `terraform validate`, it runs one test and prints the plan of the run `spec`. A bad input value, a bad reference or a bad type exits 1. `terraform validate` alone does not read the input values.
  - A new module has no `spec.yaml` at the base commit. The script runs `tests/spec-review.tftest.hcl`: the plan from an empty state. Then it runs `tests/spec-change.tftest.hcl` with the spec as its own base, which must show no change.
  - A changed spec runs `tests/spec-change.tftest.hcl`. The run `base` applies the spec of `main` with the mock provider. The run `spec` plans the spec of the PR against that state with the real AWS provider. The plan shows each update in place, replace and destroy, for example `aws_s3_bucket.bucket must be replaced` for a new bucket name.
- **The real provider in the change preview makes no AWS call.** The mock provider does not know which change forces a replace: it shows a new bucket name as an update in place. The real provider finds a replace from its schema. It gets fake keys, it skips the credential and account checks, and the run `spec` does no refresh. A plan does not apply.
- **The mock state of `main` uses fixed values.** The `mock_resource` blocks of `tests/spec-change.tftest.hcl` give a value to each attribute that the real provider reads or prints. A random value can fail the real provider, for example `Invalid String Enum Value`, and it changes the plan text at each run. Both runs read the same `tests/terraform.tfvars`, so only the change of the spec shows.
- **One hook config for all modules.** `code/gpu-inference/prek.toml` runs the checks with `lib/hooks/module.sh`. It runs the script once in each module that has a changed file. A module has no `prek.toml`, so a new module gets each check with no config.
- **`terraform_validate` runs only in roots.** In a module, `terraform init` reads the test files, and `tests/spec/` exists only during a script run. `code-validate` plans the code of a module, and a plan fails on each error that `terraform validate` finds.
- **tflint reads the test values of the module.** The `terraform_tflint` run of a module passes `--var-file=tests/terraform.tfvars`, so the AWS rules check real values. A root has no fixture. Its run reads the literals of its `module` blocks.
- **The exit code is the gate.** prek runs the hooks on each commit, and CI `checks` runs them on each PR. prek prints the plan only when a hook fails. The owner reads the plan in the PR, not in each commit.
- **The PR shows the plan.** The workflow `.github/workflows/gpu-inference-preview.yaml` runs `spec-validate.sh` in each module. It posts the plans as one PR comment, and each push replaces that comment. It is not a gate.
- **The mock provider makes no AWS call.** It uses the provider schema. A value that only AWS knows, for example the bucket ARN, shows as `(known after apply)` in the plan. So the plan text is the same on each run.

## Considered options

- **A committed `plan.txt` next to `spec.yaml`.** The PR diff would show the plan. The owner chose to keep generated files out of the module.
- **A mock data file with a fixed value for each computed attribute.** The plan would show the ARN in the bucket policy. The mock gives random values at each run, so the file must list each computed attribute of each resource type. A plan without it is already stable.
- **The input values in `spec.yaml`, as an `inputs:` key.** `inputs` is not a key of Terraform JSON syntax, so `terraform validate` fails it. The spec must stay pure Terraform.
- **The input values from the roots.** No copy of the values. But a new module has no root in phase 2, and `local.tags` is an expression. A root is code, so a code PR could change the test values.
- **The test files in `lib/hooks/` for all modules.** One copy only. But `terraform test` then needs `-test-directory`, and the owner cannot run the tests in the module by hand.

## Consequences

- Each new module copies the test files of `modules/storage/s3/tests/` and writes its own `tests/terraform.tfvars`.
- The change preview compares the spec of the PR with the spec of `main`, not with the deployed resources. Only the real plan of a root, with AWS, shows drift.
- A new resource type in a spec needs a `mock_resource` block with fixed values in `tests/spec-change.tftest.hcl`. Without it, the plan text changes at each run.
- The run `base` reads the `tests/terraform.tfvars` of the PR. A PR that removes a required variable stops the run `base` with `No value for required variable`. A new variable of the PR is not a problem: the run `base` does not use it.
