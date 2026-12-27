# GPU inference lab

Guidance for agents working in `code/gpu-inference/`. Use the terms of `CONTEXT.md`. The contract of each module is `spec.yaml` (the end state), `variables.tf` and `tests/` in `modules/<group>/<block>/` (`docs/agents/spec.md`). The owner approves it. The ADRs give the reasons. Read the ADRs that the spec names. Tell the user when a task needs a change to the contract. That change follows the two PRs of the **Base test gate**.

## Map

| Path | Holds | Rule |
|---|---|---|
| `modules/<group>/<block>/` | one building block, for example one S3 bucket: the Terraform code, the defaults of all environments, and the contract | `storage/s3` exists. More blocks follow (ADR 0018). A root can call more than one module. A module has no backend and no `provider` block. |
| `accounts/<account>/bootstrap/` | one Terraform root for each account, with its full backend as literals: the bucket `gpu-inference-<account>-tfstate`, the key `bootstrap.tfstate` | `dev` exists. |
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
| continue the work of an earlier session | the newest `Handoff` comment of the tracking issue. For older work, the newest file in `docs/handoff/` |
| draft or change the contract of a module, or fix a failed `spec-validate` or `code-validate` | `docs/agents/spec.md` |
| add a `validation`, a `precondition`, a `postcondition` or a `check` block | `docs/agents/guards.md` |

## Write Terraform

Before you write a resource of the spec, get its registry page from the Terraform MCP server. Call `search_provider_docs` with the provider version in the `.terraform.lock.hcl` of the root, then `get_provider_details`. Use the resource type, the argument names and the block names as that page gives them for that version. The spec uses the same names (`docs/agents/spec.md`).

The skills `terraform-style-guide` and `terraform-test` apply. Two rules below are decisions of this project, and they replace a rule of `terraform-style-guide`:

- The file `versions.tf` replaces `terraform.tf` and `providers.tf`.
- The resource names of ADR 0018 replace the naming rules of the skill: the name `main`, and a noun that excludes the resource type.

- In a root, put the `terraform` block, the `backend "s3"` block and the `provider` block in `versions.tf`. In a module, `versions.tf` has only `required_version` and `required_providers`. Use `main.tf` and `variables.tf` for the rest.
- A new input is a contract change: `variables.tf` and `tests/terraform.tfvars` go in the contract PR. The next code PR sets the input in the module block of each root that calls the module. In `variables.tf`, give it a `type` and a `description`. Give a required input no default. Terraform stops on an argument of a module block that the module does not declare.
- Resource names in a module tell the object (ADR 0018). The main object has the noun of its kind: `aws_s3_bucket.bucket`. A resource that sets one part of another resource has the name of that resource: `aws_s3_bucket_policy.bucket`. Two resources of one type each have the name of their role: `aws_subnet.private`, `aws_subnet.public`.
- Names follow ADR 0017: build the prefix once in `local.name`, then add only `<what>`. `bootstrap` has global names. The other components have regional names with the region code.
- Tags: each root has the tags as literals in `local.tags`. It gives them to the module as `tags`, and to `default_tags` merged with `{ Component = "<name>" }`.
- The API keys and the client IP stay out of Git (ADR 0016). For a secret, use an `ephemeral` resource or a write-only argument, so the value stays out of the state and the plan.
- Give each resource of a kept component that holds data (a bucket, an ECR repository, a secret) `lifecycle { prevent_destroy = true }`. Terraform then stops a plan that deletes it.
- A trivy finding that you accept goes in `.trivyignore`, with its reason on the line above.

## Run Terraform

Run these steps in a root, for example `accounts/dev/bootstrap`.

1. `just accounts/dev/bootstrap/tf-validate` → check: exit 0. It needs no AWS access.
2. `just accounts/dev/bootstrap/tf-plan` → check: the plan shows only the changes that you expect. Count each `destroy` and each `replace`, and name them to the user.
3. Open a PR. Your part ends here. The user applies `accounts/<account>/bootstrap` from the host. The `up` and `down` workflows apply the other components after the user approves the `lab-up` environment (ADR 0015).

## Controls

Hooks enforce these rules. A skill or this file only explains them.

- **Delete gate.** The hook `deny-delete.sh` denies `terraform destroy`, `apply -destroy`, `state rm|push|pull`, `output|show -json|-raw`, `just down`, `just tf-destroy`, and the AWS, `kubectl` and `flux` deletes. When it denies a command, stop. Give the user the exact command to run on the host.
- **Commit gate.** At the end of each turn, the hook `commit-on-stop.py` commits all changes, and the commit runs prek. When a hook fails, the commit stops and the hook gives you the error. Fix the cause before your next step.
- **Pattern gate.** The prek hooks of `code/gpu-inference/prek.toml` check one regex in each changed file. They stop a `provider` or `backend` block in a module, an override file in a module, an inline `trivy:ignore`, and a `kind: Secret` object. ESO makes each Secret in the cluster (ADR 0016). They require the S3 backend, the AWS provider and `use_lockfile` in the roots (ADR 0018).
- **Contract gate.** `spec-validate` and `code-validate` check each changed module against its contract, with Terraform itself. `docs/agents/spec.md` tells what each hook does.
- **Base test gate.** CI fails a PR that changes a check file together with code. The check files are the contract files, the hooks and the tests. The CI step "check changes in their own pull request" of `.github/workflows/checks.yaml` lists them. So a code PR always runs the checks of `main`. To change an approved expectation, open two PRs: first the contract change, then, after its merge, the new code.
