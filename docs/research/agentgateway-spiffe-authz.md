# agentgateway: authorization by the SPIFFE ID of the caller

Question: Can agentgateway on Kubernetes end mTLS with an SVID from SPIRE and check the client SVID? Can it allow or deny a request by the SPIFFE ID of the caller? Which CEL fields hold that ID?

Source: the agentgateway v1.5.0 release on GitHub, the Kubernetes 1.5.x release notes in `agentgateway/website`, and issue `agentgateway/website#1355`. Research date: 2026-12-09. Local repo state: `main` at `4e304cd`.

Related: [mcp-client-workload-identity](mcp-client-workload-identity.md): that note did not check the `source.spiffeId` field. This note shows that the field exists. It does not check a CEL rule that compares the field with a JWT claim.
Related: [agent-sandbox-container-workload-identity](agent-sandbox-container-workload-identity.md): reads the v1.8.1 source. `source.spiffeId` still exists. A SPIFFE listener requires a client SVID of the local trust domain, and federation is not supported.

Evidence tags: **[release]** is the GitHub release page `agentgateway/agentgateway` v1.5.0. **[notes]** is `content/docs/kubernetes/1.5.x/release-notes/release-notes.md` in `agentgateway/website`. **[issue]** is `agentgateway/website#1355`. **[search]** is a search result that I did not read at its source. **[inference]** is my own conclusion.

## Findings

| Claim | Source |
|---|---|
| From v1.5.0, agentgateway gets its mTLS identity and trust bundle from the SPIFFE Workload API. The same SVID can end frontend mTLS and authenticate backend connections. | [release] |
| If SPIFFE is on and agentgateway cannot get an identity, the start fails (fail closed). | [release] |
| On Kubernetes, a `spiffe` block in `AgentgatewayParameters` turns it on. The controller mounts the Workload API socket into the gateway pod. The default socket source is the SPIFFE CSI driver. A `hostPath` source also exists. The notes recommend the CSI source. | [notes] |
| Each listener and each backend opts in. A listener uses the option `agentgateway.dev/tls-certificate-source: SPIFFE`. A backend uses `backend.tls.certificateSource: SPIFFE` in an `AgentgatewayPolicy`. | [notes] |
| agentgateway rotates the SVID without a restart. | [notes] |
| CEL gets the peer ID as `source.spiffeId`: the first `spiffe://` URI SAN of the client certificate. | [release] [notes] [issue] |
| `source.identity` is an object with `trustDomain`, `namespace` and `serviceAccount`. agentgateway sets it only for an ID with the Istio shape `spiffe://<td>/ns/<ns>/sa/<sa>`. | [issue] |
| The field `source.tls.identity` in the standalone docs does not exist. A rule with it refuses every client. The issue author checked this on v1.6.0. The issue closed on 2026-10-26. | [issue] |
| A field is absent when no client certificate identity exists. Guard a rule with `has(...)`. | [search] |

## For this repo

- The microVM ID `spiffe://mcp.local/microvm/<github id>/envoy` does not have the Istio shape. Use `source.spiffeId`, not `source.identity`. [inference]
- The listener checks the client certificate against the trust bundle of its own SPIRE agent. A client from a different trust domain needs federation. I did not check that agentgateway uses the federated bundles of the Workload API. [inference]
- An L4 load balancer that passes TCP through (an AWS NLB with a TCP listener) keeps the client certificate for agentgateway. A proxy that ends TLS removes it. [inference]

## Gaps

- I did not read the agentgateway source at v1.8.1. The facts come from v1.5.0 release text and the issue on v1.6.0.
- I did not check one CEL rule that uses `source.spiffeId` and a `jwt` claim together.
- I did not check the exact YAML of the `spiffe` block in `AgentgatewayParameters`. Use `kubectl explain` or the CRD schema before you write it.
