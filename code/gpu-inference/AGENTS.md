# GPU inference lab

Guidance for agents working in `code/gpu-inference/`. Use the terms of `CONTEXT.md`. The ADRs give the reasons. Read the ADRs that a spec names.

Each module has a contract that the owner approves: `spec.yaml`, `variables.tf` and `tests/` (`docs/agents/spec.md`). Tell the user when a task needs a change to it. That change goes in its own PR, before the code.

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

Take each resource type, argument and block name from the registry page of the locked provider version. Read the version in `.terraform.lock.hcl` of the root. Get the page with the Terraform MCP tools `search_provider_docs`, then `get_provider_details`.

The skills `terraform-style-guide` and `terraform-test` apply. The first two rules below replace rules of `terraform-style-guide`.

- **Files:** `versions.tf` replaces `terraform.tf` and `providers.tf`. In a root, it holds the `terraform`, `backend "s3"` and `provider` blocks. In a module, it holds only `required_version` and `required_providers`. The rest goes in `main.tf` and `variables.tf`.
- **Resource names** tell the object (ADR 0018). The main object has the noun of its kind: `aws_s3_bucket.bucket`. A resource that sets one part of another has the same name: `aws_s3_bucket_policy.bucket`. Two resources of one type have the name of their role: `aws_subnet.private`, `aws_subnet.public`.
- **AWS names** follow ADR 0017. Build the prefix once in `local.name`, then add only `<what>`. `bootstrap` has global names. The other components have regional names with the region code.
- **Inputs:** a new input is a contract change (`variables.tf` and `tests/terraform.tfvars`). The next code PR sets it in each root that calls the module. Give it a `type` and a `description`. Give a required input no default.
- **Tags:** each root has the tags as literals in `local.tags`. It gives them to the module as `tags`, and to `default_tags` merged with `{ Component = "<name>" }`.
- **Secrets:** the API keys and the client IP stay out of Git (ADR 0016). Use an `ephemeral` resource or a write-only argument, so a secret stays out of the state and the plan. ESO makes each `Secret` object in the cluster.
- **Data:** a bucket, an ECR repository or a secret of a kept component gets `lifecycle { prevent_destroy = true }`.
- **Trivy:** a finding that you accept goes in `.trivyignore`, with its reason on the line above.

## Run Terraform

Run these steps in a root, for example `accounts/dev/bootstrap`.

1. `just accounts/dev/bootstrap/tf-validate` → check: exit 0. It needs no AWS access.
2. `just accounts/dev/bootstrap/tf-plan` → check: the plan shows only the changes that you expect. Count each `destroy` and each `replace`, and name them to the user.
3. Open a PR. Your part ends here. The user applies `accounts/<account>/bootstrap` from the host. The `up` and `down` workflows apply the other components after the user approves the `lab-up` environment (ADR 0015).

## When a hook stops you

- **A prek hook or CI fails:** fix the code, and keep the check as it is. The error tells what is wrong. The comments in `prek.toml` give the reason of each rule.
- **`deny-delete.sh` denies a delete or a read of the state:** stop. Give the user the exact command to run on the host.
