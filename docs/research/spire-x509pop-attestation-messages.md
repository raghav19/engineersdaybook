# SPIRE x509pop: the messages of one node attestation

Question: What does the SPIRE agent send to the SPIRE server in an `x509pop` node attestation? What must the server hold before the first attestation? Is the connection mTLS? Which settings does a host server and a host agent need?

Source: read on 2026-12-13. SPIRE `v1.16.0`: `pkg/common/plugin/x509pop/x509pop.go`, `pkg/common/cliprinter/internal/protojson/protojson.go`, `cmd/spire-server/cli/agent/list.go`, `doc/plugin_server_nodeattestor_x509pop.md`, `doc/spire_server.md`, `doc/spire_agent.md`. `spiffe/spire-api-sdk` `main`: `proto/spire/api/server/agent/v1/agent.proto`. `spiffe/spire-api-sdk` `v1.16.0`: `proto/spire/api/types/agent.proto`. SPIRE `v1.16.0`: `pkg/agent/manager/manager.go`, `pkg/agent/client/client.go`, `pkg/server/api/agent/v1/service.go`. Local repo state: `main` at `93ea2b3`.
Related: [agent-sandbox-container-workload-identity](agent-sandbox-container-workload-identity.md): plans the host agent and the `docker` attestor. This note covers only the node step before it.

Evidence tags: **[src]** is `x509pop.go` at `v1.16.0`. **[doc]** is a doc in `spiffe/spire` at `v1.16.0`. **[proto]** is `agent.proto` in `spire-api-sdk`. **[inference]** is my own conclusion.

The repo guide `code/mcp-sandbox/part-3-mcp-guardrails/docs/zero-trust-node-attestation.md` already explains the two checks (the CA chain, then the nonce signature) and the selectors. This note adds the message format, the open RPC, and the agent path template.

## Findings

| Claim | Source |
|---|---|
| Attestation is one gRPC stream: `rpc AttestAgent(stream AttestAgentRequest) returns (stream AttestAgentResponse)`. The proto says: "The caller is not authenticated." | [proto] |
| The first request holds `params`: `data` (the attestation data of the plugin) and `params.csr`. The CSR "is only used to convey the public key". The server sets the other SVID fields. | [proto] |
| The server answers with `challenge` (bytes), or with `result`: the agent X509-SVID and `reattestable`. The agent answers a challenge with `challenge_response` (bytes). | [proto] |
| The x509pop attestation data is JSON `{"certificates": [...]}`: the DER chain, leaf first. | [src] `AttestationData` |
| The challenge is JSON `{"ecdsa_signature": {"nonce": ...}}` or `{"rsa_signature": {"nonce": ...}}`. The response holds the nonce of the agent and the signature: `r` and `s` for ECDSA, `signature` for RSA. | [src] `Challenge`, `Response` |
| Each nonce is 32 bytes. The signed value is SHA-256 of the server nonce, then the agent nonce. | [src] `nonceLen`, `combineNonces` |
| The server plugin reads trusted node CAs from `ca_bundle_path` (PEM). `mode` defaults to `external_pki`. | [doc] server x509pop |
| The default agent ID is `spiffe://<td>/spire/agent/x509pop/<SHA1 fingerprint of the leaf>`. `agent_path_template` changes it. The doc example is `/{{ .PluginName }}/cn/{{ .Subject.CommonName }}`. The template must start with `/{{ .PluginName }}/`. | [doc] server x509pop |
| Selectors: `x509pop:subject:cn`, `x509pop:ca:fingerprint` (each chain certificate after the leaf), `x509pop:serialnumber`, `x509pop:san:<key>:<value>` from a URI SAN `x509pop://<td>/<key>/<value>`. Also `group` and `ext` when configured. | [doc] server x509pop |
| Server defaults: `bind_address` `0.0.0.0`, `bind_port` `8081`, `ca_ttl` `24h`, `default_x509_svid_ttl` `1h`, `socket_path` `/tmp/spire-server/private/api.sock`. | [doc] `spire_server.md` |
| `spire-server agent list` and the `entry` and `bundle` commands have `-output` with the values `pretty` (default) and `json`. | [doc] `spire_server.md` |
| The `Agent` type has `id` (`trust_domain`, `path`), `attestation_type`, `x509svid_serial_number`, `x509svid_expires_at`, `selectors`, `banned`, `can_reattest` and `agent_version`. | `spire-api-sdk` `v1.16.0`: `proto/spire/api/types/agent.proto`. The same fields on `main`. |
| `agent_version` is "Output only. Optional." The agent sends `version.Version()` with `PostStatus` after it starts. The server stores it, and `agent list` returns it. | SPIRE `v1.16.0`: `pkg/agent/manager/manager.go`, `pkg/server/api/agent/v1/service.go` |
| The CLI prints `-output json` with `protojson` and `UseProtoNames: true`, `EmitUnpopulated: true`, then removes nulls. So each JSON key is the proto field name (snake_case), not camelCase. | `spiffe/spire` `v1.16.0`: `pkg/common/cliprinter/internal/protojson/protojson.go` |
| `spire-api-sdk` has a tag for each SPIRE release, for example `v1.16.0`. | GitHub API, tags of `spiffe/spire-api-sdk` |
| `spire-server agent list` reads all pages (page size 1000) and prints one `ListAgentsResponse`. | `spiffe/spire` `v1.16.0`: `cmd/spire-server/cli/agent/list.go` |
| Agent: `trust_bundle_path` is the "SPIRE server CA bundle". `insecure_bootstrap` defaults to `false`. `socket_path` defaults to `/tmp/spire-agent/public/api.sock`. | [doc] `spire_agent.md` |

## For this repo

All items are [inference].

- Attestation is not mTLS. The agent has no client certificate yet. It checks the server with `trust_bundle_path`. The node proof travels inside the stream. The agent uses its new SVID as a client certificate on later calls.
- Two CAs exist. The node CA signs the node certificate, and the server reads only its public certificate (`ca_bundle_path`). The server CA signs the SVIDs, and the agent trusts it through `trust_bundle_path`.
- The node CA signs once, offline. At each attestation, the node private key signs the nonce hash. The node key never leaves the host.
- With `agent_path_template = "/{{ .PluginName }}/cn/{{ .Subject.CommonName }}"`, the agent ID stays the same after a certificate renewal. A node entry is then optional. Part 3 used the fingerprint ID plus a node entry instead.
- Set `bind_address` to `127.0.0.1` for a server and an agent on one host. The default listens on all interfaces.
- `lib/hooks/check-spec/spiffe.py` reads the output of `agent list -output json`, so a spec uses the proto field names.
- A spec can pin `agent_version` for each agent. The server version is not in `agent list`. An owner step checks it with `spire-server --version`.

## Gaps

- I did not read the agent-side code that sends the stream. The order of the messages comes from the proto comments.
- I did not run a server and an agent. No live test.
