# GPU inference lab

Guidance for agents working in `code/gpu-inference/`. Use the terms of `CONTEXT.md`. `components/<name>/spec.yaml` is the contract: the end state that the owner approves. The ADRs give the reasons. Read the ADRs that the spec names. Tell the user when a task needs a change to the spec. That change follows the two PRs of the **Base test gate**.

## Map

| Path | Holds | Rule |
|---|---|---|
| `config/` | all values, as flat YAML | The only place for a value. A file has the name of the component that reads it (ADR 0015). |
| `clusters/<region>/cluster.yaml` | the config levels of one region | `just config <region>` merges `config/` into `build/<region>/config.json`. `config-builder` writes `build/`, and git ignores it. |
| `components/<name>/` | one Terraform root, one state `<region>/<name>.tfstate` | `account` exists. `storage`, `network` and `cluster` follow (ADR 0015). The justfile is one `import` line. The recipes are in `lib/workflow/terraform.just`. |
| `addons/<name>/`, `apps/<name>/` | Kustomize components that Flux applies: Karpenter, KEDA, Envoy, vLLM. A rung is `apps/vllm/overlays/rung-N`. | Planned (ADR 0015). Each component ships as its own OCI artifact. |
| `sync/<region>/` | the tag and digest of each artifact that Flux pulls | Planned (ADR 0015). `stack-composer` writes it. |
| `lib/hooks/` | scripts that prek runs | |
| `tools/` | `config-builder`, pinned by digest in `pins.json` | The workflow `gpu-inference/tools-publisher` writes `pins.json`. |

The **kept components** (`account`, `storage`) stay. The **daily components** (`network`, `cluster`) go at each `down` (ADR 0003).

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

Before you write a resource of the spec, get its registry page from the Terraform MCP server. Call `search_provider_docs` with the provider version in the `.terraform.lock.hcl` of the component, then `get_provider_details`. Use the resource type, the argument names and the block names as that page gives them for that version. The spec uses the same names (`docs/agents/specs.md`).

The skills `terraform-style-guide` and `terraform-test` apply. Where a skill and this file differ, this file wins.

- Put the `terraform` block, the `backend "s3"` block and the `provider` block in `versions.tf`. Use `main.tf` and `variables.tf` for the rest.
- A new input touches three files in one commit: `variables.tf`, `setters.yaml` of the component, and the YAML file in `config/`. In `variables.tf`, give it a `type` and a `description`. Give a required input no default. `config-builder` stops on a name that `setters.yaml` does not list.
- Names follow ADR 0017: build the prefix once in `local.name`, then add only `<what>`. `account` has global names. The other components have regional names with the region code.
- Tags come from `var.tags` (`config/tags.yaml`) through `default_tags`, merged with `{ Component = "<name>" }`.
- The API keys and the client IP stay out of `config/` (ADR 0016). For a secret, use an `ephemeral` resource or a write-only argument, so the value stays out of the state and the plan.
- Give each resource of a kept component that holds data (a bucket, an ECR repository, a secret) `lifecycle { prevent_destroy = true }`. Terraform then stops a plan that deletes it.
- A test is `components/<name>/tests/<topic>.tftest.hcl` with `mock_provider "aws"` and `command = plan` in each `run`. `lib/hooks/terraform-test.sh` stops on a test file with no `mock_provider`, because the sandbox can reach AWS.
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
- Example: `components/account/variables.tf` and `components/account/tests/inputs.tftest.hcl`.

## Run Terraform

1. `just config <region>` → verify: `build/<region>/config.json` exists.
2. `just components/<name>/tf-validate` → verify: exit 0. It needs no AWS access.
3. `just components/<name>/tf-plan` → verify: the plan shows only the changes that you expect. Count each `destroy` and each `replace`, and name them to the user.
4. Open a PR. Your part ends here. The user applies `account` from the host. The `up` and `down` workflows apply the other components after the user approves the `lab-up` environment (ADR 0015).

## Controls

Hooks enforce these rules. A skill or this file only explains them.

- **Delete gate.** The hook `deny-delete.sh` denies `terraform destroy`, `apply -destroy`, `state rm|push|pull`, `output|show -json|-raw`, `just down`, `just tf-destroy`, and the AWS, `kubectl` and `flux` deletes. When it denies a command, stop. Give the user the exact command to run on the host.
- **Edit gate.** After each edit, the hook `prek-on-edit.sh` runs prek on the uncommitted files. For Terraform, that is `fmt`, `validate`, `tflint`, `trivy` and `test`. Fix each error before your next step.
- **Names gate.** The `test` step also runs `check-names.py` on the plans of the mock tests. It stops on each name that does not follow ADR 0017, and on a component with no mock test.
- **Spec gate.** Two hooks compare `components/<name>/spec.yaml`, the end state that the owner approves, with Terraform itself.
  - `lib/hooks/spec-validate.sh` runs when a `spec.yaml` changes. It runs `terraform validate` on the spec of each component.
  - The `test` step (`lib/hooks/terraform-test.sh`) also runs the spec-vs-code test. The test run `spec` applies the spec into a mock state, and the test run `code` plans the code against that state. Each change in the plan of the test run `code` is a difference, for example `~ noncurrent_days = 90 -> 30`. The step prints the plan. Change the Terraform to meet the spec. A new resource gets its spec entry from the owner first, then its code.
  - No check reads `lifecycle` or the backend yet (#708).
- **Kubernetes schema gate.** On a change in `addons/`, `apps/` or `sync/`, `lib/hooks/flux-schema-validate.sh` runs `flux-schema validate` with `lib/hooks/.fluxschema.yml`. It stops on an unknown field, a wrong type, a misspelled kind and a failed CEL rule of a CRD. It gets the schemas from `schemas.fluxoperator.dev` when it runs.
- **Kubernetes trivy gate.** On a change in `addons/`, `apps/` or `sync/`, `lib/hooks/k8s-trivy.sh` runs `kustomize build` on each folder, then trivy on the output. Each finding fails. Fix it, or add it to `.trivyignore` with its reason on the line above.
- **Base test gate.** CI runs the tests, specs and checks of `main` against your Terraform. It also fails a PR that changes an existing test or spec together with a `.tf` file. To change an approved expectation, open two PRs: first one that relaxes the test or spec, then, after its merge, one with the new code and the new expectation.
