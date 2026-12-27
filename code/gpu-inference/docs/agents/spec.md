# The contract of a module

The contract is the end state of a module. The owner approves it in its own PR, before the code (ADR 0018, ADR 0019). Copy the shape of `modules/storage/s3/`.

| File in `modules/<group>/<block>/` | Holds |
|---|---|
| `spec.yaml` | the resources, as Terraform JSON syntax in YAML |
| `variables.tf` | each input with its `type`, and a `validation` for each house rule |
| `tests/terraform.tfvars` | one good value for each input. Only fake or public values. |
| `tests/spec-*.tftest.hcl` | the mock tests that the hooks run |
| `tests/guards.tftest.hcl` | the bad-value tests, only in a module with a condition (`docs/agents/guards.md`) |

| Hook | PR | Passes when |
|---|---|---|
| `spec-validate` | contract | the spec is valid Terraform, and its mock plan works |
| `code-validate` | code | the code makes exactly the spec |

No check reads `depends_on`. The owner reviews it in the code PR.

## Draft a contract

1. Read the ADRs and the tables in `docs/` for the component. → done: you can name each resource and each value.
2. Get the provider version: from a `.terraform.lock.hcl` of the project, else from `get_latest_provider_version`. → done: you have one exact version.
3. Get the registry page of each resource type at that version: `search_provider_docs`, then `get_provider_details`. → done: each type has its page.
4. For each value, ask the rules of `lib/hooks/check-spec/terraform-rules.yaml` (repo root) in order. The first "yes" wins. → done: each value has one rule.
5. Write `spec.yaml`. Name the ADRs and the version in the top comment. Pin the exact version in `required_providers`. Put `prevent_destroy` and each condition in `lifecycle`. → done: each key is on its registry page, and each value comes from step 1.
6. Write `variables.tf` and `tests/terraform.tfvars`. → done: each `${var.<name>}` has a block, a value, and a `validation` for each house rule.
7. Copy the test files. In `spec-change.tftest.hcl`, write one `mock_resource` for each resource type, with a fixed value for each computed attribute. → done: each type has its block.
8. Commit. When a hook fails, fix the contract and commit again. → done: the hooks pass.
9. For a new spec, run `BASE=HEAD ../../../lib/hooks/spec-validate.sh` in the module folder. prek does not run `spec-change` for a new spec. → done: `No changes.` An `Invalid String Enum Value` error names an attribute that needs a fixed value in step 7.
10. Open the PR with the contract and its ADR only. In a new component, the code PR adds `versions.tf` and the lock file.
