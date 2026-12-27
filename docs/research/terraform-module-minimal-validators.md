# A minimal set of standard validators for a Terraform module

Question: Which standard pre-commit and CI validators for a Terraform module can replace the spec contract of `code/gpu-inference/`? The contract is `spec.yaml`, `inputs.tfvars`, `lib/hooks/spec-validate.sh`, `lib/hooks/code-validate.sh`, `lib/hooks/spec-vs-code.tftest.hcl` and their bats tests. The set must cover four goals with the least custom code. Goal 1: input validation. Goal 2: the module makes the intended resources with the intended values. Goal 3: naming rules. Goal 4: security checks.

Source: read on 2026-12-24. The Terraform docs on developer.hashicorp.com: https://developer.hashicorp.com/terraform/language/tests, https://developer.hashicorp.com/terraform/language/tests/mocking, https://developer.hashicorp.com/terraform/cli/commands/test. The GitHub latest-release API for `hashicorp/terraform`, `terraform-linters/tflint`, `terraform-linters/tflint-ruleset-terraform`, `aquasecurity/trivy`, `bridgecrewio/checkov`, `antonbabenko/pre-commit-terraform` and `terraform-docs/terraform-docs`. `pre-commit-terraform` `.pre-commit-hooks.yaml` at `master`. `tflint-ruleset-terraform` `docs/rules/terraform_naming_convention.md` at `main`. `tflint-ruleset-aws` `docs/rules/README.md` at `master`. `tflint` `docs/user-guide/calling-modules.md` at `v0.66.0`. `terraform-docs` `docs/reference/terraform-docs.md` at `master`. `google/re2` `doc/syntax.txt` and `golang/go` `src/regexp/regexp.go`. A spike in the agent sandbox with Terraform v1.17.3 and hashicorp/aws 6.75.0 from the plugin cache, on a copy of `code/gpu-inference/modules/storage/s3/`, with `mock_provider "aws"` only.
Related: [terraform-lifecycle-verification](terraform-lifecycle-verification.md): an override file can replace the `require-pattern` hook for `prevent_destroy`.

Evidence tags: **[doc]** a docs page or a source file of the tool. **[release]** a GitHub release. **[spike]** a local test in the agent sandbox on 2026-12-24, with no AWS calls. **[repo]** a file in this repo on 2026-12-24. **[inference]** a conclusion that no source states.

## Answer

1. **Plain `terraform test` asserts replace the spec contract.** One `tests/<name>.tftest.hcl` file in the module holds three parts:
   - the good input values (a `variables` block)
   - one assert for each value that the owner approves
   - one `expect_failures` run for each input validation

   It needs `mock_provider "aws"` and `command = plan`. It runs in about 1 second. [spike]
2. **The "owner approves the expected values" property stays.** The repo already treats `*.tftest.hcl` and `*/tests/*` as check files. CI requires a change to them in its own PR, and the managed settings ask the owner before an edit of `**/*.tftest.hcl`. [repo] `.github/workflows/checks.yaml`, step "check changes in their own pull request". [repo] `.devcontainer/configs/managed-settings.json`.
3. **Keep the upstream hooks that the repo has now.** `terraform_fmt`, `terraform_validate`, `terraform_tflint` and `terraform_trivy` of pre-commit-terraform, and the three prek `deny-pattern` hooks. [repo] `code/gpu-inference/prek.toml`
4. **Do not add checkov, a tflint custom plugin, conftest, CUE or terraform-docs.** None of them covers a goal that the set above does not cover. [inference] Reasons below.
5. **The one gap:** no standard tool checks "this module makes no other resource" (rule 1 of [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md)). The `deny-pattern` name hook stops a resource with a new name, but not a new resource type with the allowed name `bucket`. PR review must find it. [inference]

## The goals and the tools

| Goal | Tool | File | Custom code |
|---|---|---|---|
| 1. Input validation | `validation` blocks (exist now) | `modules/<group>/<block>/variables.tf` | none |
| 1. Proof that each validation stops a bad value | a `run` with `expect_failures = [var.<name>]` and `command = plan` | `modules/<group>/<block>/tests/<name>.tftest.hcl` | none |
| 2. Intended resources and values | `assert` blocks in a `command = plan` run, `mock_provider "aws"` | the same test file | none |
| 2. A value known only after apply (an ARN in a policy) | `mock_resource` with `defaults` and `override_during = plan` | the same test file | none |
| 2. Run the tests | one local prek hook: `terraform test` in the module folder | `modules/<group>/<block>/prek.toml` | one `entry` line |
| 3. AWS name rules of a value | the `variables.tf` validations, and `terraform_tflint` (`aws_s3_bucket_name`) on each root, which also inspects the local modules that the root calls | `code/gpu-inference/prek.toml`, `.tflint.hcl` | none |
| 3. Resource names in a module (ADR 0018) | prek builtin `deny-pattern` (exists now) | `code/gpu-inference/prek.toml` | one regex for each module |
| 3. The expected name for the test values (ADR 0017) | an `assert` on the name | the test file | none |
| 4. Security | `terraform_trivy` (exists now), ignores in `.trivyignore` | `code/gpu-inference/prek.toml` | none |
| Format, syntax, provider schema | `terraform_fmt`, `terraform_validate` (exist now) | `code/gpu-inference/prek.toml` | none |

## Facts from the sources

### `terraform test` and mocks

| Claim | Source |
|---|---|
| Terraform v1.17.3 (2026-12-02) is the latest release. The repo pins `~> 1.17.0`. | [release] https://github.com/hashicorp/terraform/releases/tag/v1.17.3. [repo] `modules/storage/s3/versions.tf` |
| "By default, the directory containing test files is named tests." Test files in the root folder "are always loaded, regardless of the -test-directory value." | [doc] `cli/commands/test` |
| "Terraform discovers test files based on their file extension: `.tftest.hcl` or `.tftest.json`." | [doc] `language/tests` |
| "Assertions within tests can reference any existing named values." | [doc] `language/tests` |
| "The test file syntax supports `variables` blocks at both the root level and within `run` blocks." | [doc] `language/tests` |
| `expect_failures` takes "resources, data sources, check blocks, input variables, and outputs". The docs "recommend only using `expect_failures` alongside `command = plan` operations." | [doc] `language/tests` |
| The default `command` is `apply`. `command = plan` is "analogous to unit testing". | [doc] `language/tests` |
| "Test mocking is available in Terraform v1.7.0 and later." "Mocked providers only generate data for computed attributes." By default, values come at `apply`, and `plan` shows "(known after apply)". | [doc] `language/tests/mocking` |
| "The `override_during` attribute accepts either `plan` or `apply` as values." It can be set in `mock_provider`, `mock_resource`, `mock_data` and the override blocks. | [doc] `language/tests/mocking` |
| `override_resource`, `override_data` and `override_module` can be at the root of a test file or in a `run` block. "Terraform does not call the underlying provider." | [doc] `language/tests/mocking` |

The facts on asserts against `lifecycle`, the backend block and the set of all addresses are in [terraform-native-policy-tools](terraform-native-policy-tools.md). An assert cannot read them. An assert that names a missing resource fails with "Reference to undeclared resource". So a test written before the code fails with a clear message, and `spec-validate.sh` (phase 2) is not necessary.

### Spike on a copy of `modules/storage/s3/`

The test file had one `variables` block with the values of `inputs.tfvars`, one `run "bucket"` with six asserts, and two `expect_failures` runs.

| Run | Result |
|---|---|
| Asserts on the bucket name, versioning, `noncurrent_days`, SSE, the four public access block flags, object ownership | pass [spike] |
| The same, with `noncurrent_days == 30` as the expected value | fail. Output: `Diff: --- actual +++ expected - 90 + 30`. [spike] |
| `bucket = "other-dev-tfstate"`, `expect_failures = [var.bucket]` | pass: the ADR 0017 prefix validation stops it [spike] |
| `tags` with no `Repo` key, `expect_failures = [var.tags]` | pass [spike] |
| `jsondecode(aws_s3_bucket_policy.bucket.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"`, plain `mock_provider "aws" {}` | fail: "Condition expression could not be evaluated at this time." The policy uses `aws_s3_bucket.bucket.arn`, which a mock gives only at apply. The error text itself names `override_during = plan`. [spike] |
| The same, with `override_during = plan` and `mock_resource "aws_s3_bucket" { defaults = { arn = "arn:aws:s3:::gpu-inference-dev-tfstate" } }` in the `mock_provider` block | pass [spike] |
| Time of `terraform test` for 4 runs | 1.1 s [spike] |
| Time of the first `terraform init -backend=false` with no lock file in the module | about 2 minutes, with the provider in the plugin cache. Not checked: the cause. [spike] |

### pre-commit-terraform

| Claim | Source |
|---|---|
| v1.110.0 (2026-12-10) is the latest release. It adds an opt-in `terraform get` to `terraform_tflint`. The repo pins v1.109.5. | [release] https://github.com/antonbabenko/pre-commit-terraform/releases/tag/v1.110.0. [repo] `code/gpu-inference/prek.toml` |
| The file has 19 hooks. None runs `terraform test`. `terraform_fmt` formats `.tftest.hcl` files. | [doc] `.pre-commit-hooks.yaml` at `master` |

So the test hook is the only local hook. [inference]

### tflint

| Claim | Source |
|---|---|
| tflint v0.66.0 (2026-11-08) and the bundled `terraform` ruleset v0.17.0 (2026-11-04) are the latest releases. | [release] https://github.com/terraform-linters/tflint/releases/tag/v0.66.0, https://github.com/terraform-linters/tflint-ruleset-terraform/releases/tag/v0.17.0 |
| "By default, TFLint only calls local modules whose the `source` is a relative path". It "emits any issues that result from the specified input variables". | [doc] tflint `docs/user-guide/calling-modules.md` at v0.66.0 |
| `terraform_naming_convention` checks the names of resources, variables, outputs, locals, modules, data sources and checks. Formats: `snake_case`, `mixed_snake_case`, `none`, or a `custom` regex. The settings are by block kind. The docs show no setting for one resource type. `enabled` defaults to `false`. | [doc] `tflint-ruleset-terraform` `docs/rules/terraform_naming_convention.md` |
| The `custom` value is "a golang regular expression". Go accepts "the syntax accepted by RE2". RE2: `(?!re)` is "NOT SUPPORTED". | [doc] same file. [doc] `golang/go` `src/regexp/regexp.go`. [doc] `google/re2` `doc/syntax.txt` |
| tflint-ruleset-aws rules "warn of possible errors that can occur at `terraform apply`" and "enforce best practices and naming conventions". The README lists no rule for S3 encryption, public access or versioning. | [doc] `tflint-ruleset-aws` `docs/rules/README.md` |

So `terraform_naming_convention` cannot replace the `deny-pattern` hook. It cannot say "only `bucket` in `storage/s3`" without a lookahead or a config for each module. [inference] tflint-ruleset-aws checks values, not security. trivy stays the security tool. [inference]

The second `terraform_tflint` run of `modules/storage/s3/prek.toml` (with `--var-file inputs.tfvars`) is not necessary. The `variables.tf` validations already check the S3 bucket name rule. The tflint run on each root inspects the module with the values of the root. The comment in that file already says so. [repo] [inference]

### Security: trivy or checkov

| Claim | Source |
|---|---|
| trivy v0.77.0 (2026-12-01) is the latest release. The repo uses it. | [release] https://github.com/aquasecurity/trivy/releases/tag/v0.77.0 |
| checkov 3.4.16 (2026-12-23) is the latest release. | [release] https://github.com/bridgecrewio/checkov/releases/tag/3.4.16 |

[terraform-name-check-tools](terraform-name-check-tools.md) says that the built-in checks of checkov overlap trivy. [trivy-terraform-prek-hook](trivy-terraform-prek-hook.md) gives the trivy hook with no network. Nothing new changes that choice. Keep trivy. Do not add checkov. [inference]

### terraform-docs

| Claim | Source |
|---|---|
| terraform-docs v0.25.1 (2026-11-12) is the latest release. | [release] https://github.com/terraform-docs/terraform-docs/releases/tag/v0.25.1 |
| `--output-check`: "check if content of output file is up to date". | [doc] `docs/reference/terraform-docs.md` |

terraform-docs writes a README from the variables and outputs. It checks none of the four goals. Leave it out. [inference]

## What the spec contract checks and the new set does not

| Check of the spec contract | New set | Verdict |
|---|---|---|
| The code makes exactly the resources of the spec (an extra resource fails) | Not covered. The name hook stops a new name only. | gap. PR review. [inference] |
| Each argument of the code is in the spec (an extra argument fails) | Not covered. An assert checks only the values that it names. | gap. trivy catches an argument that weakens security. [inference] |
| The spec is valid before code exists (`spec-validate.sh`) | A test before the code fails with "Reference to undeclared resource" ([terraform-native-policy-tools](terraform-native-policy-tools.md)) | covered |
| `lifecycle` and the backend | Not checked now either (`spec.yaml` comment: "lifecycle and the backend are not checked yet"). A builtin `require-pattern` hook with `prevent_destroy = true` on `modules/storage/s3/main.tf` can add it ([prek-builtin-pattern-hooks](prek-builtin-pattern-hooks.md)). | optional, one regex. [inference] |

## Recommended minimal hook set

| Goal | Tool | File |
|---|---|---|
| 1 | `validation` blocks, proved by `expect_failures` runs | `modules/<group>/<block>/variables.tf`, `modules/<group>/<block>/tests/<name>.tftest.hcl` |
| 2 | `terraform test` with `mock_provider "aws"`, `command = plan`, asserts. One local hook: `entry = "sh -c 'terraform init -backend=false -input=false >/dev/null && terraform test'"`, `files` on `*.tf` and `tests/*.tftest.hcl`, `pass_filenames = false`. | `modules/<group>/<block>/prek.toml` |
| 3 | `deny-pattern` for resource names. `variables.tf` validations and an assert for the value names. `terraform_tflint` with tflint-ruleset-aws. | `code/gpu-inference/prek.toml`, `.tflint.hcl` |
| 4 | `terraform_trivy` with `.trivyignore` | `code/gpu-inference/prek.toml` |
| All | `terraform_fmt`, `terraform_validate`, `deny-pattern` `tf-module-no-provider` and `tf-no-inline-trivy-ignore` | `code/gpu-inference/prek.toml` |

## Delete list

Files:

- `code/gpu-inference/lib/hooks/spec-validate.sh`
- `code/gpu-inference/lib/hooks/code-validate.sh`
- `code/gpu-inference/lib/hooks/spec-vs-code.tftest.hcl`
- `code/gpu-inference/lib/hooks/tests/spec-validate.bats`
- `code/gpu-inference/lib/hooks/tests/code-validate.bats`
- `code/gpu-inference/modules/storage/s3/spec.yaml`
- `code/gpu-inference/modules/storage/s3/inputs.tfvars`: its values move into the `variables` block of the test file.

prek hooks:

- `code/gpu-inference/modules/storage/s3/prek.toml`: `spec-validate`, `code-validate`, and the `terraform_tflint` run with `--var-file`. The new `terraform test` hook replaces all three.
- `code/gpu-inference/prek.toml`: `spec-validate-test` and `code-validate-test`.

References to change in the same PR or the next one [repo]:

- `.github/workflows/checks.yaml`: delete `spec.yaml`, `'*/spec.yaml'` and `'*/inputs.tfvars'` from the check list. Keep `'*.tftest.hcl'` and `'*/tests/*'`.
- `.devcontainer/configs/managed-settings.json`: delete the ask rules `Edit(spec.yaml)` and `Edit(**/inputs.tfvars)`. Keep `Edit(**/*.tftest.hcl)`.
- `AGENTS.md`: the row "draft or change a `spec.yaml`".
- `docs/agents/specs.md`: it describes the spec. Delete it or rewrite it for test files.
- `code/gpu-inference/AGENTS.md`: the contract text, the edit gate list and the contract gate section.
- ADR 0017 and ADR 0018: the text on `spec.yaml`, `code-validate` and the contract. A new ADR replaces those parts.
- `lib/hooks/check-spec/terraform-rules.yaml`: only `docs/agents/specs.md` refers to it. It is an orphan when that doc goes.

## Custom code that stays

- One `entry` line in each module `prek.toml` for `terraform test`. pre-commit-terraform has no test hook.
- One `deny-pattern` regex for each module (resource names), as now.
- No script, no bats test, no `yq` or `jq` step.

## Not checked

- No run of the new prek hook itself, and no full `prek run` on a changed module.
- The cause of the slow first `terraform init` in the spike. A `.terraform.lock.hcl` in the module can make it faster.
- Whether checkov makes network calls with no API key (open in older notes too).

## Blocked hosts

None. developer.hashicorp.com, raw.githubusercontent.com, github.com and the GitHub API worked.
