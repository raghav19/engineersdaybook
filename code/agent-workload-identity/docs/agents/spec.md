# Draft a SPIFFE spec

The steps for the spec of the SPIRE agents of the host (`host/spec.yaml`). The rules for each project are in `docs/agents/delivery-flow.md`, section "Spec".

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
