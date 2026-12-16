# GPU inference lab

Guidance for agents working in `code/gpu-inference/`. Use the terms of `CONTEXT.md`. `modules/<group>/<block>/spec.yaml` is the contract: the end state that the owner approves. The ADRs give the reasons. Read the ADRs that the spec names. Tell the user when a task needs a change to the spec. That change follows the two PRs of the **Base test gate**.

## Map

| Path | Holds | Rule |
|---|---|---|
| `modules/<group>/<block>/` | one building block, for example one S3 bucket: the Terraform code, the defaults of all environments, `spec.yaml` and `tests/` | `storage/s3` exists. More blocks follow (ADR 0018). A root can call more than one module. A module has no backend and no `provider` block. |
| `accounts/<account>/bootstrap/` | one Terraform root for each account, with its full backend as literals: the bucket `gpu-inference-<account>-tfstate`, the key `bootstrap.tfstate` | `dev` exists. It calls `modules/storage/s3` as `module "state"`, with the values as literals. The justfile imports `lib/workflow/terraform.just` and adds the recipe `bootstrap`. |
| `accounts/<account>/envs/<env>/<region>/<component>/` | one Terraform root for each environment, region and component, one state `<env>/<region>/<component>.tfstate` | Planned (ADR 0018). The first root (`storage`) adds `accounts/<account>/backend.s3.tfbackend`, the state bucket of the account. |
| `addons/<name>/`, `apps/<name>/` | Kustomize components that Flux applies: Karpenter, KEDA, Envoy, vLLM. A rung is `apps/vllm/overlays/rung-N`. | Planned (ADR 0015). Each component ships as its own OCI artifact. |
| `sync/<region>/` | the tag and digest of each artifact that Flux pulls | Planned (ADR 0015). `stack-composer` writes it. |
| `lib/hooks/` | scripts that prek runs | |

The **kept components** (`bootstrap`, `storage`) stay. The **daily components** (`network`, `cluster`) go at each `down` (ADR 0003).

## Docs to read

| When you | Read |
|---|---|
| start a day of the build, or decide the next task | `docs/plan.md` |
| add or change a component, or need the reason for a part | `docs/design.md` |
| change the VPC, the subnets, the NAT gateways, the endpoints or the access node | `docs/network.md` |
| change the NLB, the gateway or the WAF | `docs/front-door.md` |
| change a vLLM setting or a rung | `docs/concepts.md`, then `docs/glossary.md` for the math |
| size the nodes or estimate the load | `docs/capacity-model.md` |
| continue the work of an earlier session | the newest file in `docs/handoff/` |

## Write Terraform

Before you write a resource of the spec, get its registry page from the Terraform MCP server. Call `search_provider_docs` with the provider version in the `.terraform.lock.hcl` of the root, then `get_provider_details`. Use the resource type, the argument names and the block names as that page gives them for that version. The spec uses the same names (`docs/agents/specs.md`).

The skills `terraform-style-guide` and `terraform-test` apply. Where a skill and this file differ, this file wins.

- In a root, put the `terraform` block, the `backend "s3"` block and the `provider` block in `versions.tf`. In a module, `versions.tf` has only `required_version` and `required_providers`. Use `main.tf` and `variables.tf` for the rest.
- A new input touches, in one commit, `variables.tf` of the module and the module block of each root that calls the module. In `variables.tf`, give it a `type` and a `description`. Give a required input no default. Terraform stops on an argument of a module block that the module does not declare.
- Resource names in a module tell the object (ADR 0018). The main object has the noun of its kind: `aws_s3_bucket.bucket`. A resource that sets one part of another resource has the name of that resource: `aws_s3_bucket_policy.bucket`. Two resources of one type each have the name of their role: `aws_subnet.private`, `aws_subnet.public`. This rule replaces the name `main` of the skill `terraform-style-guide`.
- Names follow ADR 0017: build the prefix once in `local.name`, then add only `<what>`. `bootstrap` has global names. The other components have regional names with the region code.
- Tags: each root has the tags as literals in `local.tags`. It gives them to the module as `tags`, and to `default_tags` merged with `{ Component = "<name>" }`.
- The API keys and the client IP stay out of Git (ADR 0016). For a secret, use an `ephemeral` resource or a write-only argument, so the value stays out of the state and the plan.
- Give each resource of a kept component that holds data (a bucket, an ECR repository, a secret) `lifecycle { prevent_destroy = true }`. Terraform then stops a plan that deletes it.
- A test is `modules/<group>/<block>/tests/<topic>.tftest.hcl` with `mock_provider "aws"`. Use `command = plan` in each `run`. Use `command = apply` only when an assert needs a value that the plan does not know, for example an ARN. The mock provider makes no AWS call.
- A trivy finding that you accept goes in `.trivyignore`, with its reason on the line above.

## Guards in the Terraform

Use the first row that fits the value. Add a guard only where nothing else stops a mistake early.

| The value | The guard |
|---|---|
| comes from the host (`TF_VAR_*`), or becomes part of an AWS name | `validation` in `variables.tf`: the naming convention (ADR 0017), the AWS limits (length, characters), and each expected key of a map or list |
| is a literal in a `.tf` file, or a `default` | an `assert` in the mock test |
| is the result of a list data source, for example `aws_subnets` | `postcondition` on the data source: the count or the content. An empty list is not an error. |
| must match the resource that uses it: the AMI architecture and the instance type, an AZ and the instance types that it offers | `precondition` on that resource |
| is outside Terraform and changes by itself, for example a quota | `check` block. It only warns. |
| already stops the plan with a clear error: a single-object data source with no match, a bad CIDR in `cidrsubnet()` | nothing |

- Give each `validation`, `precondition` and `postcondition` one test `run` with a bad value, `command = plan` and `expect_failures`. Make each bad value break one rule only.
- Test a length limit at its edges: one value past each limit fails, and the longest good value passes.
- A mock provider gives random values. Give each data source with a condition `override_data` with good values in each test file.
- Example: `modules/storage/s3/variables.tf` and `modules/storage/s3/tests/inputs.tftest.hcl`.

## Run Terraform

Run these steps in a root, for example `accounts/dev/bootstrap`.

1. `just accounts/dev/bootstrap/tf-validate` → verify: exit 0. It needs no AWS access.
2. `just accounts/dev/bootstrap/tf-plan` → verify: the plan shows only the changes that you expect. Count each `destroy` and each `replace`, and name them to the user.
3. Open a PR. Your part ends here. The user applies `accounts/<account>/bootstrap` from the host. The `up` and `down` workflows apply the other components after the user approves the `lab-up` environment (ADR 0015).

## Controls

Hooks enforce these rules. A skill or this file only explains them.

The `test` step and `spec-validate.sh` find each module: each folder in `modules/` with a `spec.yaml`, at any depth. The `test` step runs when a `.tf` or test file in `modules/` changes, not for a change in a root. It skips a module that has only its spec.

- **Delete gate.** The hook `deny-delete.sh` denies `terraform destroy`, `apply -destroy`, `state rm|push|pull`, `output|show -json|-raw`, `just down`, `just tf-destroy`, and the AWS, `kubectl` and `flux` deletes. When it denies a command, stop. Give the user the exact command to run on the host.
- **Edit gate.** After each edit, the hook `prek-on-edit.sh` runs prek on the uncommitted files. For Terraform, that is `fmt`, `validate`, `tflint`, `trivy` and `test`. Fix each error before your next step.
- **Names gate.** The `test` step also runs `check-names.py` on the plans of the mock tests. It takes the name prefixes from the folders in `accounts/`: `<project>-<account>` and `<project>-<env>`. It stops on a name with no prefix, and on a name with a part two times after the prefix (`use1-private-use1-az1`). It does not know the region code. So it does not stop a regional name with no region code: build each regional name from `local.name` (ADR 0017). The `test` step also stops on a module with code and no test.
- **Pattern gate.** prek builtin hooks check one regex in each changed file (`code/gpu-inference/prek.toml`). `tf-test-has-mock` stops a test with no `mock_provider "aws"`, because the sandbox can reach AWS. `tf-module-no-provider` stops a `provider` or `backend` block in a module. `tf-names-<group>-<block>` allows only the resource names of that module, for example `bucket` in `storage/s3` (ADR 0018). A new module adds its own hook. `tf-no-inline-trivy-ignore` stops `trivy:ignore` in a `.tf` file.
- **Spec gate.** Two hooks compare `modules/<group>/<block>/spec.yaml`, the end state that the owner approves, with Terraform itself.
  - `lib/hooks/spec-validate.sh` runs when a `spec.yaml` changes. It runs `terraform validate` on the spec of each module.
  - The `test` step (`lib/hooks/terraform-test.sh`) also runs the spec-vs-code test. The test run `spec` applies the spec into a mock state, and the test run `code` plans the code against that state. Each change in the plan of the test run `code` is a difference, for example `~ noncurrent_days = 90 -> 30`. The step prints the plan. Change the Terraform to meet the spec. A new resource gets its spec entry from the owner first, then its code.
  - No check reads `lifecycle` or the backend yet (#708).
- **Base test gate.** CI runs the tests, specs and checks of `main` against your Terraform. It also fails a PR that changes an existing test or spec together with a `.tf` file. To change an approved expectation, open two PRs: first one that relaxes the test or spec, then, after its merge, one with the new code and the new expectation.
