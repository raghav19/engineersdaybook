# The contract of a module

The contract of a module is its end state. The owner approves it in the contract PR, before the code exists (ADR 0018, ADR 0019). Paths in this file start at `code/gpu-inference/`, unless the text names the repo root.

## The files

| File in `modules/<group>/<block>/` | Holds |
|---|---|
| `spec.yaml` | the resources only: the end state, a Terraform module in the shape of Terraform JSON syntax, written in YAML |
| `variables.tf` | each input with its `type`, and a `validation` block for each house rule, for example the ADR 0017 prefix |
| `tests/terraform.tfvars` | one set of good input values. Only fake or public values: a secret gets a fake value. `terraform test` loads this file by itself. |
| `tests/spec-review.tftest.hcl`, `tests/spec-change.tftest.hcl`, `tests/spec-vs-code.tftest.hcl` | the mock tests that the hooks run |
| `tests/guards.tftest.hcl` | the bad-value tests, only in a module with a condition (`docs/agents/guards.md`) |

## The hooks

`prek.toml` runs these hooks in each module that has a changed file (`lib/hooks/module.sh`). A new module gets them with no change to the hook config.

- `spec-validate` (contract PR, `lib/hooks/spec-validate.sh`) runs when `spec.yaml`, `variables.tf`, `tests/terraform.tfvars`, `tests/spec-review.tftest.hcl` or `tests/spec-change.tftest.hcl` changes. It runs `terraform validate` on the spec with `variables.tf`, then prints the mock plan of the spec:
  - A new module (no `spec.yaml` on `main`) gets `spec-review`: the plan from an empty state.
  - A changed spec gets `spec-change`: a mock apply of the spec of `main`, then a plan of your spec. That plan uses the real provider, fake keys and no refresh. It shows each update, replace and destroy.
  - The workflow `gpu-inference/preview` posts the same plan as one PR comment. The owner reviews it there.
- `code-validate` (code PR, `lib/hooks/code-validate.sh`) runs when a `.tf` file of the module or `tests/spec-vs-code.tftest.hcl` changes, but not for `variables.tf` alone. First it compares each `lifecycle` setting of the resources with the spec, because a plan does not show them. The order of a list counts. It leaves out the conditions. Then the test run `spec` applies the spec into a mock state, and the test run `code` plans the code against that state. Each change in the plan of the test run `code` is a difference, for example `~ noncurrent_days = 90 -> 30`. Last, it runs `tests/guards.tftest.hcl` when the module has this file: each condition of the code must stop its bad value. Change the Terraform to meet the spec. A new resource gets its spec entry from the owner first, then its code.
- `terraform_tflint_module` runs tflint in the module with the values of `tests/terraform.tfvars`, so the AWS rules check real values.
- The pattern hooks of `prek.toml` check the backend and the provider in the roots. A module has neither.
- No check reads `depends_on`. The owner reviews it in the code PR.

So the spec is complete. It has each argument that the code sets, and each required argument. An argument in the code that the spec does not have is a difference.

## Draft a contract

Draft each name from the registry docs of the pinned provider, as an infra developer writes code from the docs. Example: `modules/storage/s3/spec.yaml`.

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
11. Open one pull request with the contract and its ADR only. The ADR gives the reason and the decision. The owner reviews each contract entry against its ADR. The code comes in the next pull request. For a new component, that pull request writes `versions.tf` and the lock file.
