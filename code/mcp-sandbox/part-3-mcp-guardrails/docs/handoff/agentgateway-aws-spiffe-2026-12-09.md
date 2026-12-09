# Handoff: part 3 MCP guardrails on the AWS agentgateway, with authorization by SPIFFE ID

Written on 2026-12-09 at about 20:30 UTC. The index of all handoff documents is `docs/handoff.md` at the root of the repo.

Each claim in this document was true when I wrote it. The state can change. Check branches, PRs and clusters before you act on a claim.

## Goal

Part 3 was never finished. The owner wants to run the part 3 MCP gateway on the agentgateway of the GPU inference lab on EKS. The owner builds that lab in a separate worktree. The gateway must allow or deny each incoming request by the SPIFFE ID of the caller.

This session only did research. No manifest changed, and nothing ran on a cluster.

## Read these first (do not copy them here)

- The research of this session: `docs/research/agentgateway-spiffe-authz.md`. It has the agentgateway facts, the CEL fields and the gaps.
- The older note on the two identities (SVID and JWT): `docs/research/mcp-client-workload-identity.md`.
- The part 3 design: `code/mcp-sandbox/part-3-mcp-guardrails/docs/arch.md`, sections 4 and 5.
- The node attestation handoff: `code/mcp-sandbox/part-3-mcp-guardrails/docs/handoff/node-attestation.md`.
- The AWS lab: `code/gpu-inference/docs/adr/0004-private-vpc-one-nat-and-an-nlb-in-front-of-agentgateway.md` on `main`. `code/gpu-inference/docs/design.md` and the 5-day plan `code/gpu-inference/docs/plan.md` are only on the branch `gpu-inference/p2-vpc`.
- The full transcript of this session: `/home/agent/.claude/projects/-home-agent-engineersdaybook/dc8cd4c7-4e5c-4b2d-92f8-21e9af223ce9.jsonl`.

## State of part 3 on `main` (checked on 2026-12-09)

- The manifests for agentgateway, routes, MCP servers and the six policies exist. Nothing shows that they ran together on a cluster.
- Part 3 pins agentgateway v1.6.0. The AWS lab uses v1.8.1.
- `platform/policies/authn-jwt/policy.yaml` has an empty JWKS (`{"keys":[]}`). Part 3 deploys no Dex and no Keycloak. Every JWT fails.
- The Envoy in the microVM holds no connection to the gateway (`docs/arch.md`, the table of parts).
- `platform/addons/istio-ingress/spire-route.yaml` has a `TODO: untested on a cluster`.
- `docs/arch.md` section 5 names the listener option `agentgateway.dev/tls-certificate-source: SPIFFE` and `source.spiffeId`. No manifest uses them yet.

## Design that this session recommends (the owner did not approve it)

1. An NLB with a TCP listener in front of agentgateway. The NLB does not end TLS, so agentgateway sees the client SVID.
2. Two listeners on the gateway:
   - One for the LLM routes with the API key, for OpenCode.
   - One for `/mcp` with mTLS and the SVID from SPIRE.
3. A CEL rule on `source.spiffeId` that allows only `spiffe://mcp.local/microvm/<github id>/envoy`.
4. The SPIRE server runs on EKS. The microVM agent attests across the NLB with `x509pop`. The server uses an `UpstreamAuthority` with a CA that stays the same across each bring-up of EKS. Without it, the trust bundle changes each day.
5. Istio is not needed on EKS at first. A NetworkPolicy protects the hop from the gateway to ext-mcp.

## Open decisions for the owner

1. Where do the manifests live? A new folder `sync/aws-eks/` in part 3, or the `platform/` folder of `code/gpu-inference/`? The recommendation is part 3, so that each project keeps its own ADRs.
2. Where does the SPIRE server run? On EKS (recommended), or on k3s with federation to EKS? Federation needs a check first (see "Not verified").
3. Which issuer signs the user JWT: Dex or Keycloak? `docs/arch.md` says Dex. The comment in `authn-jwt/policy.yaml` says Keycloak.
4. Is an MCP gateway that runs only while the GPU lab runs acceptable?

## Next steps

1. Get the answers to the open decisions. Record each as an ADR in `code/mcp-sandbox/part-3-mcp-guardrails/docs/adr/`. The folder does not exist yet. → check: each ADR has the status `accepted`.
2. Read the `spiffe` field of `AgentgatewayParameters` in the CRD schema of v1.8.1 (the `flux-schema-catalog` MCP server or the CRD chart). → check: the YAML passes a dry run on the EKS cluster.
3. Deploy SPIRE on EKS and attest the microVM. → check: `spire-server agent list` shows the microVM agent.
4. Add the mTLS listener and the CEL rule. → check: a call with the microVM SVID passes, and a call without a client certificate fails at the handshake.
5. Add the JWT issuer and fill the JWKS. → check: a call with the SVID and no JWT returns 401.

## Not verified

- The facts on agentgateway come from the v1.5.0 release text and the Kubernetes 1.5.x release notes. Nobody read the v1.8.1 source.
- Nobody checked that agentgateway uses the federated bundles of the Workload API.
- Nobody checked one CEL rule that uses `source.spiffeId` and a `jwt` claim together.
- Nobody checked that the system node on EKS (t4g, arm64) can run the ext-mcp image. The Dockerfile has no arm64 build check.

## Traps

- Do not use `source.tls.identity`. The field does not exist, and the rule refuses every client (issue `agentgateway/website#1355`).
- Do not use `source.identity` for the microVM ID. agentgateway sets it only for IDs with the Istio shape `/ns/<ns>/sa/<sa>`.
- An ALB or an NLB TLS listener ends TLS and removes the client certificate. Use an NLB TCP listener.
- The EKS cluster goes down each day. A SPIRE server with a self-signed CA makes a new trust bundle at each start. The microVM agent then fails to attest.
- Do not run `herdr` commands in the sandbox. The sandbox has no Herdr socket.

## Suggested skills

- `grilling`: to settle the open decisions with the owner.
- `domain-modeling`: to write the ADRs.
- `gitops-knowledge`: for the Flux objects on EKS.
- `aws-containers` and `aws-networking`: for the NLB, the AWS Load Balancer Controller and EKS.
- `tdd`: for the attack cases in `tests/`.
- `asd-ste100` and `pr`: for each text and each PR body.
