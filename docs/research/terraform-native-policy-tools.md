# Terraform policy, Sentinel and test asserts for a Terraform spec check

Question: Can HashiCorp Terraform policy (`tfpolicy`, `.policy.hcl`), Sentinel or the asserts of a `.tftest.hcl` file check the spec of a Terraform component? The check must run offline in prek and in GitHub Actions, with no HCP Terraform account. Which of the five rules can each tool keep? Is there another open-source tool for plans that [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md) does not rate?

Source: read on 2026-12-14. The Terraform policy docs v0.5.x (beta) and the HCP Terraform docs in `hashicorp/web-unified-docs` at `main`. The `CHANGELOG.md` and source of `hashicorp/terraform` v1.17.3. The file lists of `releases.hashicorp.com/tfpolicy`, `/tfpolicy-plugin` and `/sentinel`, and the license files in the release zips. The Kyverno docs in `kyverno/website` at `main` and the source of `kyverno/kyverno` v1.20.0. The docs of KICS v2.2.3 and `turbot/steampipe-plugin-terraform` v1.3.0. The GitHub API for the licenses, the release dates and the archive state. Local tests with Terraform v1.17.3 and the AWS provider v6.75.0 from the plugin cache.
Related: [terraform-lifecycle-verification](terraform-lifecycle-verification.md): an override file covers rule 5, which a test assert cannot read.
Related: [terraform-module-minimal-validators](terraform-module-minimal-validators.md): agrees that asserts fit rules 2, 3 and 4. It adds `override_during = plan` for a value known only after apply, and recommends asserts with no spec file.
Related: [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md): this note adds Terraform policy, Sentinel, the Kyverno CLI, KICS and Steampipe. It agrees that test asserts cover rules 2, 3 and 4, and it adds the errors for rules 1 and 5.
Related: [hashicorp-terraform-agent-skills](hashicorp-terraform-agent-skills.md): the `terraform-policy` skill writes files for the `tfpolicy` CLI. This note gives the license and the offline limits of that CLI.
Related: [terraform-custom-conditions](terraform-custom-conditions.md): a test assert also cannot read `lifecycle` or the backend block.

Evidence tags: **[doc]** a docs page. **[src]** source code, a changelog or a release file at the named version. **[spike]** a local test in the agent sandbox on 2026-12-14, with `mock_provider "aws"` and no AWS calls. **[inference]** a conclusion that no source states.

## The five rules

1. The plans have each resource address of the spec, and no other managed resource (exact set).
2. Each spec value is in the planned values (subset).
3. A list item matches the item at the same position.
4. A JSON string, for example a bucket policy, compares as data.
5. `lifecycle` (for example `prevent_destroy`) and the `terraform` backend block (for example `use_lockfile`) come from the `.tf` files.

## Answer

| Tool | Version, date | License | Offline, no HCP Terraform | Rules | Verdict |
|---|---|---|---|---|---|
| Terraform policy (`tfpolicy`, `tfpolicy-plugin`) | 0.5.0, 2026-10-15. Docs say beta. Terraform v1.17.0 says GA. | Proprietary EULA. Not open source. | Not proved. `tfpolicy test` reads only mock resources. A real plan needs `terraform plan -policies` and the closed `tfpolicy-plugin`. | 2, 3, 4. Rule 1 only by type, not by address. Not rule 5. | out: license |
| Sentinel CLI | 0.41.1, 2026-12-03 | Proprietary EULA. Not open source. | The CLI runs locally. The `tfplan/v2` mock data comes from HCP Terraform. | Not checked in detail | out: license |
| Asserts in `.tftest.hcl`, `mock_provider`, `command = plan` | Terraform v1.17.3, 2026-12-02 | BUSL-1.1 (the Terraform CLI that the repo uses now) | Yes [spike] | 2, 3, 4. Not 1. Not 5. | keep for 2, 3, 4 |
| Kyverno CLI, `ValidatingPolicy` with `evaluation.mode: JSON` | v1.20.0, 2026-11-12 | Apache-2.0 | Yes [inference] | 1 to 4 with CEL, one expression for each rule. Not 5. | poor |
| KICS | v2.2.3, 2026-12-04 | Apache-2.0 | Yes [inference] | Custom queries are Rego. | out: Rego |
| Steampipe and `steampipe-plugin-terraform` | v2.6.0, 2026-12-08, and v1.3.0, 2026-11-17 | AGPL-3.0 (CLI), Apache-2.0 (plugin) | Yes [inference] | SQL over `.tf` files and plan JSON. `lifecycle` yes. Backend no. | poor |
| `kyverno-json` | v0.0.3, 2024-05-31 | Apache-2.0 | | | out: archived |

1. **No new tool keeps all five rules with an open license.** [inference]
2. **Terraform policy and Sentinel are out.** Both ship under a HashiCorp EULA, not an open-source license. [src]
3. **Test asserts stay the best fit for rules 2, 3 and 4.** Rules 1 and 5 need a small step outside the test, as the old note says. [spike]
4. **An undeclared resource in an assert gives a clear error at `terraform test`.** `terraform validate` does not report it. [spike]

## Terraform policy (`tfpolicy`)

| Claim | Source |
|---|---|
| Terraform policy is "a policy-as-code framework that integrates directly with Terraform providers". Policies are HCL. "At runtime, HCP Terraform can evaluate and enforce policies". | [doc] `content/terraform-policy/v0.5.x (beta)/docs/policy/index.mdx` |
| The docs workflow: test policies locally with `tfpolicy`, then connect the VCS repo to HCP Terraform, and start a workspace run. | [doc] same page, "Workflow" |
| The docs folder has v0.1.x to v0.5.x. Each folder has the label "(beta)". | [src] `content/terraform-policy/` |
| Terraform v1.17.0 (2026-10-21): "Terraform Policy is now generally available. The `-policies` flag for `plan`, `apply`, and `query` no longer requires an experimental build". | [src] terraform `CHANGELOG.md` v1.17.3 |
| Releases of `tfpolicy` and `tfpolicy-plugin`: 0.1.0 (2026-07-09) to 0.5.0 (2026-10-15). | [src] `releases.hashicorp.com/tfpolicy/`, `Last-Modified` of each `linux_amd64` zip |
| Each zip has only the binary, `EULA.txt` and `TermsOfEvaluation.txt`. The EULA covers "Company's proprietary application software solely in machine-readable, executable, object-code form". | [src] `tfpolicy_0.5.0_linux_amd64.zip`, `tfpolicy-plugin_0.5.0_linux_amd64.zip` |
| `github.com/hashicorp/tfpolicy` gives HTTP 404. I found no public source. | [src] |
| The CLI has three commands: `test`, `validate`, `version`. | [doc] `docs/policy/install.mdx` |
| `tfpolicy test` reads `.policy.hcl` files and `.policytest.hcl` files. A test file has mock `resource` blocks with `attrs` or `prior_attrs`. It does not read a plan or `.tf` files. | [doc] `reference/cli/test.mdx`, `reference/test/resource.mdx` |
| Before a test, `tfpolicy` "installs the specified providers and validates your policies and tests against the providers' schemas". So the first run needs the registry or a mirror. | [doc] `reference/cli/test.mdx` |
| `terraform plan -policies=<dir>` exists in the open Terraform CLI v1.17.3. `terraform plan -help` does not show it. | [src] `internal/command/arguments/plan.go` L57. [spike] |
| Terraform starts `tfpolicy-plugin rpcapi` from `$PATH` or from `TF_POLICY_PLUGIN`, and talks gRPC to it. | [src] `internal/policy/client.go` L116-128, `internal/command/meta_policy.go` L46 |
| The plugin gets an `Entitlement` (host, token, org) "to call the TFC/TFE entitlement-set endpoint". A local backend gives `nil`. | [src] `internal/policy/policy.go` L77-84, `meta_policy.go` L57-70 |
| With no plugin, `terraform plan -policies=./policies` prints "Failed to connect to policy engine", then plans, and exits 0. So a missing plugin fails open. | [src] `internal/command/plan.go` L106-114. [spike] |
| `terraform test` has no `-policies` flag. | [src] `internal/command/arguments/test.go` |
| `meta` of a `resource_policy` has `module_path`, `operation`, `provider_type`, `tfe_stack`, `tfe_workspace` and `type`. It has no resource name and no address. | [doc] `reference/policy/resource-policy.mdx`, "`meta` object attributes" |
| `core::getresources(type, filter)` returns all resources of one type. | [doc] `reference/functions/getresources.mdx` |
| `core::jsondecode` is in the function list. | [doc] `reference/functions/index.mdx` |

How Terraform policy would express the rules:

- Rule 1: only partly. A `resource_policy "*"` can check `meta.type` against a list, and `core::length(core::getresources(...))` can count each type. No policy can name an address. [doc], [inference]
- Rules 2 and 3: `condition = attrs.rule[0].id == "abort-mpu"`. [doc], [inference]
- Rule 4: `core::jsondecode(attrs.policy)`. [doc], [inference]
- Rule 5: no. `attrs` holds the provider attributes, and the docs name no `lifecycle` or backend field. [inference]
- Not verified: does `tfpolicy-plugin` evaluate a local plan with a `nil` entitlement? The auto mode classifier stopped the run of the downloaded binary, so no spike ran it.

## Sentinel

| Claim | Source |
|---|---|
| The latest release is 0.41.1. Its `linux_amd64` zip has `Last-Modified` 2026-12-03. | [src] `releases.hashicorp.com/sentinel/` |
| The zip has only `sentinel`, `EULA.txt` and `TermsOfEvaluation.txt`, the same files as the `tfpolicy` zip. | [src] `sentinel_0.41.1_linux_amd64.zip` |
| HCP Terraform makes the mock data for the Terraform imports: the **Download Sentinel mocks** button, or the Plan Export API with the type `sentinel-mock-bundle-v0`. | [doc] `content/terraform-docs-common/docs/cloud-docs/policy-enforcement/test/sentinel.mdx` |
| The Sentinel CLI can run offline on mock files. Mocks from a local plan need HCP Terraform, or custom code that converts the plan JSON. | [inference] |

## Asserts in `.tftest.hcl` (Terraform v1.17.3)

The spike used one root module: an `aws_s3_bucket` with `prevent_destroy`, an `aws_s3_bucket_lifecycle_configuration` with two `rule` blocks, an `aws_s3_bucket_policy` from `jsonencode`, and a `backend "s3"` block with `use_lockfile = true`. `terraform init -backend=false`, then `terraform test`.

| Rule | Assert | Result |
|---|---|---|
| 2 | `aws_s3_bucket.state.bucket == "example-state"` | pass. A wrong value fails with a `Diff:` of actual and expected. [spike] |
| 3 | `aws_s3_bucket_lifecycle_configuration.state.rule[0].noncurrent_version_expiration[0].noncurrent_days == 90`, `...rule[1].id == "abort-mpu"` | pass [spike] |
| 4 | `jsondecode(aws_s3_bucket_policy.state.policy).Statement[0].Condition.Bool["aws:SecureTransport"] == "false"` | pass [spike] |
| 4 | `jsondecode(aws_s3_bucket_policy.state.policy) == { ... }`, the whole document in a different key order | pass [spike] |
| 1 | `length(aws_s3_bucket) == 1` | `Invalid reference`: "A reference to a resource type must be followed by at least one attribute access, specifying the resource name." [spike] |
| 1 | `length(keys(resource)) == 3` | `Invalid reference`: "The "resource" object must be followed by two attribute names: the resource type and the resource name." [spike] |
| 5 | `aws_s3_bucket.state.lifecycle[0].prevent_destroy == true` | `Unsupported attribute`: "This object has no argument, nested block, or exported attribute named "lifecycle"." [spike] |
| 5 | `terraform.backend.s3.use_lockfile == true` | `Invalid "terraform" attribute`: "The only supported attributes are terraform.workspace ... and terraform.applying". [spike] |
| a resource that the code does not have | `aws_s3_bucket.missing.bucket == "x"` | `terraform test` fails: "Reference to undeclared resource. A managed resource "aws_s3_bucket" "missing" has not been declared in the root module." [spike] |
| the same | `terraform validate` | "Success! The configuration is valid." for each probe above. `validate` reads the `tests` folder (it has a `-no-tests` flag), but it does not check the references in an assert. [spike], [src] `internal/command/arguments/validate.go` L47-48 |

So:

- No assert can see the set of all planned addresses. A resource that the `.tf` files add, and that no assert names, passes. Rule 1 needs the `resource_changes` of `terraform test -json -verbose`, as in the old note. [spike], [inference]
- No assert can read `lifecycle` or the backend block. Rule 5 needs a parse of the `.tf` files. [spike]
- A test written before the code fails with a clear error that names the missing resource. [spike]

## Other open-source tools

| Claim | Source |
|---|---|
| A Kyverno `ValidatingPolicy` "can be applied to any JSON payload". The docs show a policy on a Terraform plan, with `spec.evaluation.mode: JSON`, CEL `matchConditions` and CEL `validations`. "To evaluate JSON policies, use the Kyverno CLI." | [doc] `kyverno/website` `src/content/docs/docs/policy-types/validating-policy.mdx`, "JSON Payloads" |
| `kyverno apply` has the flag `--json`: "Path to JSON payload files". | [src] kyverno v1.20.0 `cmd/cli/kubectl-kyverno/commands/apply/command.go` L224 |
| CEL is not Turing complete and has no recursion, so one generic CEL rule cannot walk a nested spec. Each spec value needs its own expression. | [inference] |
| `kyverno-json` is archived. Its README says "JMESPath based JSON processing is deprecated". | [src] GitHub API, `kyverno/kyverno-json` `README.md` |
| KICS scans a plan JSON: "The `planned_values` will be extracted ... and scanned as a normal terraform file". "The queries are written in Rego". | [doc] KICS v2.2.3 `docs/platforms.md` L158-160, `docs/creating-queries.md` L3 |
| The Steampipe Terraform plugin reads `.tf` files, state files and plan JSON (`configuration_file_paths`, `plan_file_paths`). The `terraform_resource` table has a `lifecycle` column. The plugin has no table for the `terraform` block or the backend. | [src] `steampipe-plugin-terraform` v1.3.0 `docs/index.md`, `terraform/table_terraform_resource.go` L89, `docs/tables/` |

## Open questions

- Does `tfpolicy-plugin` 0.5.0 run with no entitlement and no network? Only a run of the binary can show it, and its EULA must allow that use.
- No spike ran the Kyverno CLI, KICS or Steampipe.

## Blocked hosts

The proxy refused `api.releases.hashicorp.com` (CONNECT 403). The file lists on `releases.hashicorp.com` gave the same versions. `github.com`, `api.github.com`, `raw.githubusercontent.com` and `releases.hashicorp.com` worked.
