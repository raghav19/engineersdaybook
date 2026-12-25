# The Terraform skills of hashicorp/agent-skills, for the HCL of gpu-inference

Question: Which agent skills does HashiCorp supply for Terraform? Which skills help the agent write the HCL of `code/gpu-inference/`, with a local Terraform CLI and no HCP Terraform account? Where does a skill not agree with the conventions of this repo?

Source: read on 2026-12-13. `hashicorp/agent-skills` at commit `5e30fa5c867ba6777c37e4206babfd08049c396f`, through the GitHub MCP tool: `SKILLS.md`, `plugins/terraform/skills/terraform-style-guide/SKILL.md`, `plugins/terraform/skills/terraform-test/SKILL.md` and `plugins/terraform/skills/terraform-policy/SKILL.md`. On 2026-12-13, `terraform-test/references/MOCK_PROVIDERS.md` as installed by #664. The other reference files and `SECURITY.md` were not read in full.
Related: [terraform-module-minimal-validators](terraform-module-minimal-validators.md): a mock gives a computed value only at apply. `override_during = plan` makes it known at plan.

Related: [terraform-custom-conditions](terraform-custom-conditions.md): a condition on a data source needs `override_data` in these mock tests, and `expect_failures` works best with `command = plan`.
Related: [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): the tfctl skill is for the HCP Terraform API. These skills are for the HCL.
Related: [terraform-native-policy-tools](terraform-native-policy-tools.md): the `tfpolicy` CLI of the `terraform-policy` skill ships under a HashiCorp EULA, and `tfpolicy test` reads only mock resources.
Related: [opentofu-and-hcl-contract-tools](opentofu-and-hcl-contract-tools.md): OpenTofu v1.13.11 has `mock_provider` and `override_resource`, but `tofu test` crashes on the `import` block of the `account` tests.

Evidence tags: **[src]** means a file of `hashicorp/agent-skills` at the commit above. **[repo]** means a file in this repo on 2026-12-13. **[measured]** means a command run in the agent sandbox. **[inference]** means my conclusion from the facts.

## Answer

1. The catalog has 16 Terraform skills and 4 Packer skills. All have the lifecycle status `active`. The install command is `npx skills add hashicorp/agent-skills/<installation-path>`. [src] `SKILLS.md`
2. Most Terraform skills are not for this repo [src] `SKILLS.md`, [inference]:
   - Provider development: `new-terraform-provider`, `provider-*` (7 skills), `run-acceptance-tests`.
   - Azure: `azure-verified-modules`.
   - HCP Terraform: `terraform-stacks`. `terraform-policy` writes `.policy.hcl` files for the `tfpolicy` CLI, and it converts Sentinel policies. Its `meta.tfe_workspace` fields are HCP Terraform fields.
3. Two skills are for the HCL that the agent writes: `terraform-style-guide` and `terraform-test`. [src] the two `SKILL.md` files
4. `refactor-module` and `terraform-search-import` can help later, when a component splits or the agent imports a resource. Not read. [inference]

## terraform-style-guide

| Rule of the skill | Evidence | This repo |
|---|---|---|
| Files: `terraform.tf` for versions, `providers.tf`, `main.tf`, `variables.tf`, `outputs.tf`, `locals.tf`. | [src] `terraform-style-guide/SKILL.md`, "File Organization" | Not the same. The components use `versions.tf` (`code/gpu-inference/components/account/versions.tf`). The layout comes from ADR 0015. [repo] |
| Each variable has `type` and `description`. Each output has `description`. | [src] "Variables", "Outputs" | Agrees. tflint can check it. [inference] |
| `for_each` before `count`. `count` only for a resource that is on or off. | [src] "Dynamic Resource Creation" | No conflict. |
| Names in lowercase with underscores, singular, `main` for the only instance. | [src] "Naming Conventions" | No conflict. |
| Tags through `default_tags` in the provider, or a `local.common_tags` map. | [src] "Provider Configuration", "Example Structure" | The tags come from `config/tags.yaml` as one map. [repo] |
| Run `terraform fmt` and `terraform validate`, then `tflint` and `checkov` or `tfsec`. | [src] "Validation Tools" | prek runs `terraform_fmt`, `terraform_validate`, `terraform_tflint` and `terraform_trivy` (`prek.toml`). trivy replaces tfsec. [repo] |

## terraform-test

| Rule of the skill | Evidence | This repo |
|---|---|---|
| The default `command` of a `run` block is `apply`. It creates real resources. | [src] `terraform-test/SKILL.md`, "Core Concepts" | The test of the state bucket uses `mock_provider "aws"` and `command = plan` (`components/account/tests/state_bucket.tftest.hcl`). The prek hook `terraform-test` runs each test in the sandbox, and the sandbox has AWS access through iron-proxy. A test with no mock provider can create real resources. [repo], [inference] |
| File names `*_unit_test.tftest.hcl` (plan) and `*_integration_test.tftest.hcl` (apply). | [src] "File Structure" | Not the same: `state_bucket.tftest.hcl`. [repo] |
| Mock providers need Terraform 1.7.0 or later. | [src] "Reference Files" | The sandbox has Terraform v1.17.3 ([terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md)). |
| `expect_failures` for negative tests of a `validation` block. | [src] "Validation rules" | No conflict. |
| `references/MOCK_PROVIDERS.md`, "Limitations": "mocks don't work with `command = apply`". | [src] `terraform-test/references/MOCK_PROVIDERS.md` | Not true here. `run "policy_denies_requests_without_tls"` in `state_bucket.tftest.hcl` uses `command = apply` with `mock_provider "aws"`. It passes with no network (`HTTPS_PROXY=http://127.0.0.1:9`) and fake AWS keys, Terraform v1.17.3, 2026-12-13. [measured] |
| Mocks are "not a good fit" for real provider API behavior and real resource dependencies. | [src] `MOCK_PROVIDERS.md`, "When to Use Mocks" | A mock test does not show AWS errors at apply, or changes to existing resources. `just tf-plan` shows the diff against the state. Only a real apply shows the AWS errors. [inference] |

## For this repo

- Install `terraform-style-guide` and `terraform-test` with `just skills-add hashicorp/agent-skills terraform-style-guide terraform-test` (`docs/agents/skills.md`). [inference]
- The project `AGENTS.md` of `code/gpu-inference/` must say that the repo conventions win over a skill: `versions.tf`, the file names of the tests, and `mock_provider` with `command = plan` in each test. [inference]
- A text rule in a skill does not stop the agent. A hook or a prek check can enforce the rules that matter, for example "each test file has a `mock_provider`". [inference]
