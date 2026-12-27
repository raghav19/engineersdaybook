# The contract of a module

The contract is the end state of a module. The owner approves it in the contract PR, before the code exists (ADR 0018, ADR 0019). Paths start at `code/gpu-inference/`, unless the text names the repo root.

## The files

| File in `modules/<group>/<block>/` | Holds |
|---|---|
| `spec.yaml` | the resources only: the end state, a Terraform module in the shape of Terraform JSON syntax, written in YAML |
| `variables.tf` | each input with its `type`, and a `validation` block for each house rule, for example the ADR 0017 prefix |
| `tests/terraform.tfvars` | one set of good input values. Only fake or public values: a secret gets a fake value. `terraform test` loads this file by itself. |
| `tests/spec-review.tftest.hcl`, `tests/spec-change.tftest.hcl`, `tests/spec-vs-code.tftest.hcl` | the mock tests that the hooks run |
| `tests/guards.tftest.hcl` | the bad-value tests, only in a module with a condition (`docs/agents/guards.md`) |

## The hooks

| Hook | Runs in | Passes when |
|---|---|---|
| `spec-validate` | the contract PR | the spec and `variables.tf` are valid Terraform, and the mock plan works |
| `code-validate` | the code PR | the code makes exactly the spec: the same plan, the same `lifecycle` settings, and each condition stops its bad value |

The comments in `lib/hooks/spec-validate.sh` and `lib/hooks/code-validate.sh` explain each step.

- The spec is complete: it has each argument that the code sets. An argument that only the code has fails `code-validate`.
- When `code-validate` fails, change the Terraform. A new resource gets its spec entry from the owner first.
- In a `lifecycle` list, the order counts.
- The owner reviews the mock plan in the PR comment of the workflow `gpu-inference/preview`.
- No check reads `depends_on`. The owner reviews it in the code PR.

## Draft a contract

Example: `modules/storage/s3/spec.yaml`.

1. Read the decisions for the component: its ADRs and the tables in `docs/`. → done: you can name each resource and each value that a decision sets.
2. Get the provider source and version. All components use the same provider version.
   - If a component uses the provider, read the exact version from its `.terraform.lock.hcl`, for example `hashicorp/aws 6.75.0`.
   - If no component uses it, get the latest version with the Terraform MCP tool `get_latest_provider_version`.
   → done: you have one exact version.
3. For each resource type, get its registry page at that version from the Terraform MCP server: `search_provider_docs`, then `get_provider_details`. → done: each resource type of the spec has its page.
4. For each value, ask the rules of `lib/hooks/check-spec/terraform-rules.yaml` at the repo root, in order. The first "yes" gives the form of the value in the spec, and its place in the code. → done: each value has one rule.
5. Write `spec.yaml`:
   - A top comment with the ADRs of step 1, and the exact version of step 2.
   - `terraform: required_providers: aws: {source: hashicorp/aws, version: 6.75.0}`, with the exact version of step 2. A spec with no code has no lock file, so a range is not stable.
   - `resource: <type>: <name>: <arguments>`, with the values of step 4. Use the names from the argument list of the page.
   - `lifecycle`: write its settings in the resource, for example `prevent_destroy: true` for a resource that holds data.
   - A `precondition` or `postcondition`: write it in `lifecycle`, with its bad-value run in `tests/guards.tftest.hcl` (`docs/agents/guards.md`).
   → done: each key of the spec is an argument on its registry page. Each value has its rule from step 4, and comes from a decision of step 1.
6. Write `variables.tf`: one `variable` block for each `${var.<name>}` of the spec, with its `type`. Add a `validation` block for each house rule that the ADRs of step 1 set for the input (`docs/agents/guards.md`). → done: each `${var.<name>}` of the spec has its block, and each house rule has its `validation`.
7. Write `tests/terraform.tfvars`: one good value for each variable, from the decisions of step 1. Give a secret a fake value, for example `mock-not-a-secret`. → done: each variable has a value, and each value passes each `validation`.
8. Copy the three test files from `modules/storage/s3/tests/`. In `spec-change.tftest.hcl`, write one `mock_resource` block for each resource type of the spec. Give each computed attribute a fixed value that the real provider accepts, for example `region = "us-east-1"`. → done: `tests/` has the three files, and each resource type has its `mock_resource` block.
9. From the repo root, run `prek run --files <path of spec.yaml> <path of variables.tf> <path of tests/terraform.tfvars>`. `terraform validate` reports some errors only after you fix the first errors, so run it again after each fix. → done: exit 0.
10. A new spec gets `spec-review` in prek, so `spec-change` does not run yet. Commit, then run `BASE=HEAD ../../../lib/hooks/spec-validate.sh` in the module folder. This runs `spec-change` with your spec as the base. → done: exit 0 and `No changes.` An error such as `Invalid String Enum Value` names a computed attribute that needs a fixed value in step 8.
11. Open one PR with the contract and its ADR only. The owner reviews each entry against its ADR. The code comes in the next PR. For a new component, that PR also writes `versions.tf` and the lock file.
