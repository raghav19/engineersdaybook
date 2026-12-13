# Specs

A spec (`spec.yaml`) is the end state of one component, as data. The owner approves it before the code exists. Then a checker in `lib/hooks/` compares the real state with it, and the agent changes the code until they match.

## Draft a Terraform spec

`lib/hooks/check-spec/terraform.py` compares each plan with the spec. It needs no adapter. A plan does not show the `lifecycle` blocks or the `terraform` block, so the checker reads them from the `.tf` files next to the spec.

Draft each name from the registry docs of the pinned provider, as an infra developer writes code from the docs.

1. Read the decisions for the component: its ADRs and the tables in the `docs/` of the project. → done: you can name each resource and each value that a decision sets.
2. Read the provider source and version from the `.terraform.lock.hcl` of the component, for example `hashicorp/aws 6.75.0`. A new component gets its `versions.tf` and lock file in the spec pull request. → done: you have one exact version.
3. For each resource type, get its registry page at that version from the Terraform MCP server: `search_provider_docs`, then `get_provider_details`. → done: each resource type of the spec has its page.
4. Write `spec.yaml`:
   - A top comment with the provider and version of step 2.
   - Under `resources`, each address, for example `aws_subnet.private["az1"]`, with the values that the decisions set.
   - Use the names from the argument list of the page. AWS sets the attributes of the attribute reference (`arn`, `id`), so a spec has none of them.
   - For a decision that only the `.tf` files show, use the Terraform block names: `lifecycle` under a resource (`prevent_destroy: true`), or a top-level `terraform` map (`backend: {s3: {use_lockfile: true}}`).
   → done: each key of the spec is an argument on its registry page, or a key of a `lifecycle` or `terraform` block. Each value comes from a decision of step 1.
5. Open a pull request with the spec only. The owner reviews it. The code comes in the next pull request.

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

The agent does not change an approved spec in a code pull request. Follow the relax-then-change flow of `code/gpu-inference/AGENTS.md` ("Base test gate").
