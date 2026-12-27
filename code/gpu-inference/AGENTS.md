# GPU inference lab

Guidance for agents working in `code/gpu-inference/`. Use the terms of `CONTEXT.md`. The ADRs give the reasons. Read the ADRs that a spec names.

Each module has a contract that the owner approves (`docs/agents/spec.md`). Tell the user when a task needs a change to it.

## Map

| Path | Holds |
|---|---|
| `modules/<group>/<block>/` | one building block, with its contract. `storage/s3` exists. |
| `accounts/<account>/bootstrap/` | the Terraform root of the account. `dev` exists. |
| `accounts/<account>/envs/<env>/<region>/<component>/` | one root and one state for each component (planned, ADR 0018) |
| `addons/<name>/`, `apps/<name>/` | the Kustomize components that Flux applies (planned, ADR 0015) |
| `sync/<region>/` | the tag and digest of each artifact. `stack-composer` writes it (planned, ADR 0015). |

`bootstrap` and `storage` are **kept components**. `network` and `cluster` are **daily components**: each `down` removes them (ADR 0003).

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
| write a Kubernetes or Flux manifest | the schema, with `mcp__flux-schema-catalog__grep_catalog` and `grep_schema` |
| add a `validation`, a `precondition`, a `postcondition` or a `check` block | `docs/agents/guards.md` |

## Write Terraform

Take each type, argument and block name from the registry page of the version in `.terraform.lock.hcl`: `search_provider_docs`, then `get_provider_details`.

The skill `terraform-style-guide` applies, but the first two rules replace its rules.

- **Files:** `versions.tf` holds the `terraform`, `backend` and `provider` blocks. The rest goes in `main.tf` and `variables.tf`.
- **Resource names** tell the object, never `main` (ADR 0018): `aws_s3_bucket.bucket`, `aws_s3_bucket_policy.bucket`. Two of one type have their role: `aws_subnet.private`, `aws_subnet.public`.
- **AWS names** are `local.name` and `<what>` (ADR 0017). Only `bootstrap` has names with no region code.
- **Inputs:** a new input is a contract change. Give it a `description`. A required input has no default. The next code PR sets it in each root.
- **Tags:** each root has them as literals in `local.tags`. It gives them to the module as `tags`, and to `default_tags` merged with `{ Component = "<name>" }`.
- **Secrets:** the API keys and the client IP stay out of Git, the state and the plan (ADR 0016). Use an `ephemeral` resource or a write-only argument.
- **Account ID:** take it from a reference (`aws_iam_role.ci.arn`) or `data.aws_caller_identity`. A workflow reads an ARN from a repo secret.
- **Data:** a kept resource that holds data gets `prevent_destroy = true`.

## Run Terraform

1. `just accounts/dev/bootstrap/tf-validate` → check: exit 0.
2. `just accounts/dev/bootstrap/tf-plan` → check: only the changes that you expect. Name each `destroy` and `replace` to the user.
3. Open a PR. Your part ends here. The user applies `bootstrap` from the host. The `up` and `down` workflows apply the rest (ADR 0015).

## Traps

- In the sandbox, commit Terraform with `TMPDIR="$PLUGIN_UNIX_SOCKET_DIR" git commit`. Without it, tflint fails with `bind: permission denied`.
- When `deny-delete.sh` denies a command, stop. Give the user the exact command to run on the host.
