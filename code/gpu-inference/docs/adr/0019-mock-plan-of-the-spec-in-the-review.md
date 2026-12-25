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
  | `tests/spec-vs-code.tftest.hcl` | a mock apply of the spec, then a plan of the code against that state | `code-validate.sh` |

- **The scripts make the spec module on each run.** Terraform cannot read YAML as code. The scripts write `tests/spec/spec.tf.json` with `yq`, copy `variables.tf`, and remove `tests/spec/` at the end. Git ignores it.
- **`tests/terraform.tfvars` holds only fake or public values.** It is a test fixture, not the values of an environment. Each root gives the real values ([ADR 0018](0018-values-in-terraform-roots-and-kustomize-overlays.md)). A secret gets a fake value, for example `mock-not-a-secret`. An IP address is a documentation address, for example `203.0.113.10/32`. The API keys never reach Terraform, and your IP comes only as `TF_VAR_client_ip` at `just up` ([ADR 0016](0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)). The [Terraform docs](https://developer.hashicorp.com/terraform/language/tests) say that `terraform test` loads `terraform.tfvars` in the test folder, and that its values apply only to the tests.
- **`spec-validate` runs the mock plan.** After `terraform validate`, it runs `terraform test -filter=tests/spec-review.tftest.hcl` and prints the plan. A bad input value, a bad reference or a bad type exits 1. `terraform validate` alone does not read the input values.
- **One hook config for all modules.** `code/gpu-inference/prek.toml` runs the checks with `lib/hooks/module.sh`. It runs the script once in each module that has a changed file. A module has no `prek.toml`, so a new module gets each check with no config.
- **`terraform_validate` runs only in roots.** In a module, `terraform init` reads the test files, and `tests/spec/` exists only during a script run. `code-validate` plans the code of a module, and a plan fails on each error that `terraform validate` finds.
- **tflint reads the test values of the module.** The `terraform_tflint` run of a module passes `--var-file=tests/terraform.tfvars`, so the AWS rules check real values. A root has no fixture. Its run reads the literals of its `module` blocks.
- **The exit code is the gate.** prek runs the hooks on each commit, and CI `checks` runs them on each PR. prek prints the plan only when a hook fails. The owner reads the plan in the PR, not in each commit.
- **The PR shows the plan.** The workflow `.github/workflows/gpu-inference-preview.yaml` runs `spec-validate.sh` in each changed module. It posts the plans as one PR comment, and each push replaces that comment. It is not a gate.
- **The mock provider makes no AWS call.** It uses the provider schema. A value that only AWS knows, for example the bucket ARN, shows as `(known after apply)` in the plan. So the plan text is the same on each run.

## Considered options

- **A committed `plan.txt` next to `spec.yaml`.** The PR diff would show the plan. The owner chose to keep generated files out of the module.
- **A mock data file with a fixed value for each computed attribute.** The plan would show the ARN in the bucket policy. The mock gives random values at each run, so the file must list each computed attribute of each resource type. A plan without it is already stable.
- **The input values in `spec.yaml`, as an `inputs:` key.** `inputs` is not a key of Terraform JSON syntax, so `terraform validate` fails it. The spec must stay pure Terraform.
- **The input values from the roots.** No copy of the values. But a new module has no root in phase 2, and `local.tags` is an expression. A root is code, so a code PR could change the test values.
- **The test files in `lib/hooks/` for all modules.** One copy only. But `terraform test` then needs `-test-directory`, and the owner cannot run the tests in the module by hand.

## Consequences

- Each new module copies the test files of `modules/storage/s3/tests/` and writes its own `tests/terraform.tfvars`.
- The mock plan shows the end state from an empty state. It does not show the effect of a change on a deployed resource. Only the real plan of a root, with AWS, shows a replace, a destroy or drift.
