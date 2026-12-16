# Specs

A spec (`spec.yaml`) is the end state of one module, as data. The owner approves it before the code exists. Then a checker in `lib/hooks/` compares the real state with it, and the agent changes the code until they match.

## Draft a Terraform contract

The contract of a Terraform module is four files in `modules/<group>/<block>/`. The owner approves them in phase 2, before the code exists.

| File | Holds |
|---|---|
| `spec.yaml` | the resources only: the end state, a Terraform module in the shape of Terraform JSON syntax, written in YAML |
| `variables.tf` | each input with its `type`, and a `validation` block for each house rule, for example the ADR 0017 prefix |
| `inputs.tfvars` | one set of good input values |
| `prek.toml` | the hooks of the module. Copy `code/gpu-inference/modules/storage/s3/prek.toml`. |

The `prek.toml` of the module runs three hooks in the module folder. The `AGENTS.md` of the project tells what each hook does.

- `spec-validate` (phase 2): `terraform validate` checks each key, each type and each reference of the spec, with `variables.tf`.
- `code-validate` (phase 3): the spec-vs-code test, with the values of `inputs.tfvars`. The code must make exactly the end state of the spec.
- `terraform_tflint`: the AWS rules check the values of `inputs.tfvars`.

So the spec is complete. It has each argument that the code sets, and each required argument. An argument in the code that the spec does not have is a difference.

Draft each name from the registry docs of the pinned provider, as an infra developer writes code from the docs. Example: `code/gpu-inference/modules/storage/s3/spec.yaml`.

1. Read the decisions for the component: its ADRs and the tables in the `docs/` of the project. → done: you can name each resource and each value that a decision sets.
2. Get the provider source and version. All components of a project use the same provider version.
   - If a component of the project uses the provider, read the exact version from its `.terraform.lock.hcl`, for example `hashicorp/aws 6.75.0`.
   - If no component uses it, get the latest version with the Terraform MCP tool `get_latest_provider_version`.
   → done: you have one exact version.
3. For each resource type, get its registry page at that version from the Terraform MCP server: `search_provider_docs`, then `get_provider_details`. → done: each resource type of the spec has its page.
4. For each value, ask the rules of `lib/hooks/check-spec/terraform-rules.yaml` in order. The first "yes" gives the form of the value in the spec, and its place in the code. → done: each value has one rule.
5. Write `spec.yaml`:
   - A top comment with the ADRs of step 1, and the exact version of step 2.
   - `terraform: required_providers: aws: {source: hashicorp/aws, version: 6.75.0}`, with the exact version of step 2. A spec with no code has no lock file, so a range is not stable.
   - `resource: <type>: <name>: <arguments>`, with the values of step 4. Use the names from the argument list of the page.
   - `lifecycle` and the backend: write the decision in the top comment. No check reads them yet (#708).
   → done: each key of the spec is an argument on its registry page. Each value has its rule from step 4, and comes from a decision of step 1.
6. Write `variables.tf`: one `variable` block for each `${var.<name>}` of the spec, with its `type`. Add a `validation` block for each house rule that the ADRs of step 1 set for the input. → done: each `${var.<name>}` of the spec has its block, and each house rule has its `validation`.
7. Write `inputs.tfvars`: one good value for each variable, from the decisions of step 1. → done: each variable has a value, and each value passes each `validation`.
8. Copy `prek.toml` from `code/gpu-inference/modules/storage/s3/`. In `code/gpu-inference/prek.toml`, add the hook `tf-names-<group>-<block>` with the resource names of the spec. → done: the module has its `prek.toml`, and the names hook lists each resource name of the spec.
9. From the repo root, run `prek run --files <path of spec.yaml> <path of variables.tf> <path of inputs.tfvars>`. `terraform validate` reports some errors only after you fix the first errors, so run it again after each fix. → done: exit 0.
10. Open one pull request with the contract and its ADR only. The ADR gives the reason and the decision. The owner reviews each contract entry against its ADR. The code comes in the next pull request. For a new component, that pull request writes `versions.tf` and the lock file.

## Draft a SPIFFE spec

`lib/hooks/check-spec/spiffe.py` compares the output of `spire-server agent list -output json` with the spec. It needs no adapter.

1. Read the decisions for the component: its ADRs. → done: you can name each SPIFFE ID and each value that a decision sets.
2. Read the pinned SPIRE version from the ADR, for example `v1.16.0`. → done: you have one exact version.
3. Read `proto/spire/api/types/agent.proto` in `spiffe/spire-api-sdk` at the tag of that version. → done: you have the field list of the `Agent` type.
4. Write `spec.yaml`:
   - A top comment with the proto file and the tag of step 2.
   - One block for each function. Node attestation is `node-attestation.agents.<SPIFFE ID>`.
   - Use the proto field names. The CLI prints the same names.
   - Write only the values that stay the same for each certificate. The serial number, the expiry time, `x509pop:ca:fingerprint` and `x509pop:serialnumber` change.
   → done: each key of the spec is a field of the proto, and each value comes from a decision of step 1.
5. Open a pull request with the spec and its ADR only. The owner reviews it. The code comes in the next pull request.

## Change a spec

The agent does not change an approved spec or a file of a Terraform contract in a code pull request. Put the change and its ADR change in one pull request, with no code. The code comes in the next pull request, after this one merges. The CI step "check changes in their own pull request" in `.github/workflows/checks.yaml` fails a pull request that changes a contract file and code together.
