# Handoff: SPIRE node attestation on the host, through the spec harness

Written on 2026-12-13. The index of all handoff documents is `docs/handoff.md` at the root of the repo.

Each claim in this document was true when I wrote it. Check branches, PRs and the host before you act on a claim.

## Goal

Step 1 of the sandbox identity: a SPIRE server and a SPIRE agent run on the host as systemd system units. The agent proves the host with `x509pop`. A long-running agent builds it in a deterministic loop: the owner approves a `spec.yaml`, and `lib/hooks/check-spec/spiffe.py` decides when the work is done.

This handoff continues step 4 of [`agent-workload-identity-container-2026-12-12.md`](agent-workload-identity-container-2026-12-12.md). It changes two points of that handoff. The SPIRE server runs on the host, not in k3s. The units are system units, not user units.

## State of the work

| Item | State |
|---|---|
| PR #690 `check-spec/spiffe.py`, its test (14 cases), the prek hook `check-spec-spiffe-test`, the research note | Open. The owner reviews it. |
| `spec.yaml` and ADR 0003 | Not started. They are the next PR. |
| SPIRE on the host | Nothing installed. The k3s SPIRE server of part 3 did not answer from the sandbox. |
| Old worktree `engineersdaybook.worktrees/spire-host-agent` | Holds an uncommitted markdown draft of the spec (`code/agent-workload-identity/docs/specs/host-node-attestation.md`). Use its decisions and paths, then remove the worktree. |

## The flow (the owner checked each step in this session)

1. Make the node CA. It signs `node.crt` for the key `node.key`.
2. Start `spire-server`. It reads the node CA certificate (`ca_bundle_path`).
3. Export the server bundle into `bundle.pem` for the agent. The agent needs it before the first attestation, to trust the server.
4. Start `spire-agent`. It reads `node.crt`, `node.key` and `bundle.pem`.
5. The agent sends `node.crt`. The server checks that the node CA signed it.
6. The server sends a nonce. The agent signs it with `node.key`. The server checks the signature with the public key in `node.crt`.
7. The server issues the agent SVID and writes the agent record. `spire-server agent list -output json` prints that record.

## Decisions of the owner in this session

| Topic | Choice |
|---|---|
| Server | On the host, systemd system unit `spire-server.service`, on `127.0.0.1:8081` |
| Node attestor | `x509pop` |
| Units | System units in `/etc/systemd/system/` with `User=`. No `--user` units. |
| Checker | One checker for each type of code: `lib/hooks/check-spec/spiffe.py`. No adapter. It reads the SPIRE output itself. |
| Input of the check | Only `spire-server agent list -output json`. No collector script. |
| Spec keys | The field names of `spiffe/spire-api-sdk` at the pinned SPIRE version. The CLI prints the same names. |
| Spec shape | One block for each function. Step 1 is `node-attestation.agents.<SPIFFE ID>`. |
| Version | Pinned everywhere: `agent_version` in the spec, the schema version in a header comment, the sha256 of the release archive, and an owner step for `spire-server --version`. SPIRE `v1.16.0`. |
| Mock | The sandbox runs the real binaries and the same CA script as the host. Only the key material differs. |
| Spec and ADR | `spec.yaml` says what must exist. ADR 0003 says how (the CA parameters). Both go in one PR, before the implementation. |
| Implementer | The agent does what the sandbox allows. The owner does the host steps. Both are part of the spec. |

## Open choices for the spec PR

The agent recommended the first option of each. The owner did not answer yet.

1. Two system users (`spire-server`, `spire-agent`), or one user `spire`.
2. The node CA key stays root-only in `/etc/spire/node-ca/`, or the owner removes it after setup.
3. `agent_path_template = "/{{ .PluginName }}/cn/{{ .Subject.CommonName }}"`, so the agent ID stays the same after a new node certificate. Without it, each certificate adds an agent record, and the rule "this agent and no other" fails.
4. Lifetimes: node CA 5 years, node certificate 1 year. Key type ECDSA P-256. Review only, or also an owner check with `openssl`.
5. A SPIFFE section in `docs/agents/specs.md`: take each key from the proto at the pinned version.
6. Where the owner steps live. `check-spec/spiffe.py` refuses any top-level key other than `node-attestation`. So the owner steps go in ADR 0003 or a README, or the checker must allow one more key.

## Next steps

| # | Work | Check |
|---|---|---|
| 1 | The owner reviews and merges #690 | Merged |
| 2 | The owner answers the open choices | Each one has an answer |
| 3 | PR: `code/agent-workload-identity/host/spec.yaml` and ADR 0003. Read the proto at the tag `v1.16.0` again. | The owner approves. `check-spec/spiffe.py` accepts the spec shape. |
| 4 | PR: `make-node-ca.sh`, `server.conf`, `agent.conf`, the two units, a mock script, and a prek hook that pipes the mock output into the checker | The hook passes. A wrong CN in the mock makes it fail. |
| 5 | The owner installs on the host and runs the owner steps | `spire-server agent list -output json` piped into `check-spec/spiffe.py` exits 0 |
| 6 | Close the stale PRs #279, #280, #241 and #171 | No open PR changes `.msb/` |
| 7 | Later: the block `workload-attestation`, then the `mtls` helper and the gateway, as in the handoff of 2026-12-12 | Each block passes on the mock and on the host |

## Not verified

- No SPIRE process ran in this session. The test of #690 uses sample output built from the proto, not a real `agent list`.
- The exact `agent_version` string of a release binary. Expected: `1.16.0`.
- The download of the SPIRE release in the sandbox. The proxy can block it.
- A listener on `127.0.0.1:8081` under nono in the sandbox.
- That the managed `ask` rule `Edit(spec.yaml)` matches a `spec.yaml` in a subfolder.
- The CI split rule and the base-branch test step know only Terraform files. They do not protect a SPIFFE spec yet.

## Traps

- The agent attests again at each SVID renewal. An expired `node.crt` stops the agent when its SVID expires.
- `bundle.pem` matters only at the first start. The server CA rotates every 24 hours, and the agent keeps the new bundle in its data folder. Export the bundle again before you remove that folder.
- SPIRE 1.16 rejects an agent ID outside `/spire/agent/x509pop/`. An `agent_path_template` must start with `/{{ .PluginName }}/`.
- systemd does not allow a comment at the end of a setting line.
- `RuntimeDirectoryPreserve=yes` keeps the socket folder of the agent after a restart. Step 2 mounts that folder into a container.
- The CA fingerprint and the serial number change with each certificate. A spec must not name them.
- Do not run `herdr` commands in the sandbox. Never print a key.

## Research

- [`spire-x509pop-attestation-messages.md`](../../../../docs/research/spire-x509pop-attestation-messages.md) (in #690): the messages, the CLI JSON names, `agent_version`.
- [`agent-sandbox-container-workload-identity.md`](../../../../docs/research/agent-sandbox-container-workload-identity.md): the plan for steps 2 and 3.
- [`zero-trust-node-attestation.md`](../../../mcp-sandbox/part-3-mcp-guardrails/docs/zero-trust-node-attestation.md): the two signatures and the selectors.
- [`agent-harness-controls.md`](../../../../docs/research/agent-harness-controls.md): the gates of the harness.

## Suggested skills

- `grilling`: for the open choices.
- `domain-modeling`: for ADR 0003 and `CONTEXT.md`.
- `tdd`: for the mock hook (a wrong CN, a second agent, a missing agent).
- `asd-ste100` and `pr`: for each text and each PR body.
