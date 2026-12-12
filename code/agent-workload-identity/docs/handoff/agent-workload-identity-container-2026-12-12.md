# Handoff: agent workload identity for the Compose sandbox

Written on 2026-12-12 at about 22:10 UTC. The index of all handoff documents is `docs/handoff.md` at the root of the repo.

Each claim in this document was true when I wrote it. The state can change. Check branches, PRs, the cluster and the host before you act on a claim.

This session did research and design only. No code, manifest or cluster changed.

## Goal

The owner wants to continue `code/agent-workload-identity/` on the new sandbox in `.devcontainer/`. The sandbox gets a SPIFFE ID. Its private key never enters the agent container. A gateway allows or denies each MCP call by that ID.

## What changed since the handoff of 2026-11-07

The handoff `agent-workload-identity-status.md` in this folder describes the msb microVM design. Most of it is now out of date:

- PR #349 removed msb and the folder `.msb/`. The recipes `host-register` and `vm-register` and their templates went with it.
- The `msbvm` plugin and the delegate in `plugin/` and `delegate/` have no VM to attest now.
- PRs #279 and #280 are still open. They change `.msb/justfile`, which does not exist. PR #241 and PR #171 are also open and stale.
- Still valid: the SPIRE server and the node CA of part 3 on k3s, `x509pop` node attestation, and the naming rules of ADR 0002.
- The sandbox is now rootful Docker on `runc`, with nono in the agent container and iron-proxy as the only way out. Read `.devcontainer/README.md`.

## Read these first (do not copy them here)

- The research of this session: `docs/research/agent-sandbox-container-workload-identity.md`. It has the SPIRE, docker attestor, iron-proxy, ghostunnel and agentgateway facts.
- The two identities (SVID and user JWT): `docs/research/mcp-client-workload-identity.md`.
- The gateway side: `docs/research/agentgateway-spiffe-authz.md` and `code/mcp-sandbox/part-3-mcp-guardrails/docs/handoff/agentgateway-aws-spiffe-2026-12-09.md`.
- The spike D1 of the `docker` attestor on rootful Docker: `docs/research/podman-sandbox-runtimes.md`, section "Results of spike D1".
- The old design and its decisions: `code/agent-workload-identity/docs/workload-attestation.md`, ADR 0001 and ADR 0002 in `code/agent-workload-identity/docs/adr/`.

## The recommended design (the owner did not approve it yet)

```text
host:  SPIRE agent (systemd user unit, x509pop node, docker attestor)
          | Workload API socket, mounted only into the mtls container
sandbox compose:
  agent ---plain HTTP---> mtls (ghostunnel client) ---mTLS + SVID---> agentgateway
  agent ---> iron-proxy ---> internet (no change)
```

1. The workload is the sandbox Compose project, not the Claude process.
2. The ID is `spiffe://mcp.local/node/<host>/user/<user>/sandbox/<compose-project>`.
3. A host SPIRE agent uses the built-in `docker` attestor. No custom plugin, no delegate and no Delegated Identity API.
4. A new service `mtls` runs ghostunnel in client mode with `--use-workload-api-addr`. It holds the SVID in memory. Only this container gets the socket.
5. The entry selectors are the Compose labels `com.docker.compose.project` and `com.docker.compose.service`, and `image_config_digest`. The parent is the node entry.
6. agentgateway has an mTLS listener with the SPIFFE certificate source and a CEL rule on `source.spiffeId`.

The reasons for each part are in the research note, section "For this repo".

The design has one new risk. The `mtls` container is a second container with a route out. It reaches only one fixed target, the gateway. ADR 0003 must record this change to the rule "only the proxy has a way out".

## Open decisions for the owner

1. **Where does the gateway live?** On k3s with part 3, or on the EKS GPU lab? agentgateway has no federation, so the SPIRE server must be where the gateway is. EKS needs a CA that stays the same across each bring-up. The recommendation is k3s first.
2. **Must the user JWT stay out of the agent container?** If yes, the route is agent, then iron-proxy (adds the JWT), then ghostunnel. Nobody checked this route. iron-proxy ends and starts all TLS again. The recommendation: the direct route now, and decide at step 5.
3. **Accept the `mtls` container as a second way out**, limited to the gateway?

## Next steps

1. Get the answers to the open decisions. → check: the owner answered each one.
2. Write ADR 0003 that replaces ADR 0001. Update `CONTEXT.md` (microVM, VMM and delegate become sandbox and key holder). → check: the ADR has the status `accepted`.
3. Close PRs #279, #280, #241 and #171 as replaced. Remove `plugin/` and `delegate/` in the same PR as the ADR or after it. → check: no open PR changes `.msb/`.
4. Add the recipes `host-register`, `agent-up` and `sandbox-register` in a `justfile` in `code/agent-workload-identity/`. → check: `spire-server agent list` shows the host agent.
5. Add the service `mtls` to `.devcontainer/compose.yaml`: read-only root, no capabilities, the socket mount. → check: ghostunnel logs the SVID ID. A Workload API call in the agent container finds no socket.
6. Add the mTLS listener and the CEL rule on the gateway. → check: a call through `mtls` passes. A call with no client certificate fails at the handshake.
7. Later: join the user JWT and the SVID at the gateway.

## Not verified

- ghostunnel in a hardened container on this host.
- The cgroup path of a sandbox container on this host, and the `docker` attestor result for it.
- A SPIRE 1.16.0 agent against the part 3 server. The server is probably 1.15.5. SPIRE usually upgrades the server before the agents. Check the server version first.
- A systemd user unit after logout. It can need `loginctl enable-linger`.
- The live cluster state: the old entries `node-omarchy`, `delegate-omarchy` and `vm-omarchy-sandbox-dev`, and the unit `awi-spire-agent`. The kubernetes MCP server did not connect in this session.

## Traps

- SPIRE 1.16.0 requires agent IDs under `/spire/agent`. A custom agent ID fails.
- `docker:image_id` is a tag string. Use `image_config_digest` to pin the image content.
- A SPIRE agent in a container sees PID 0 for a caller in another container. The old Compose tutorial uses `pid: host` for this reason. A host agent does not need it.
- spiffe-helper writes the key to a file. iron-proxy cannot read it. Do not use it for this design.
- Do not use `source.identity` or `source.tls.identity` in the CEL rule. See `agentgateway-spiffe-authz.md`.
- The research agent of this session wrote in the main checkout. Its edits to tracked files vanished before they were committed. Only the new untracked note stayed. Work in a worktree and commit early.
- Do not run `herdr` commands in the sandbox. The sandbox has no Herdr socket.
- Never print a key, a token or a join token.

## Suggested skills

- `grilling`: to settle the three open decisions with the owner.
- `domain-modeling`: for ADR 0003 and the changes in `CONTEXT.md`.
- `gitops-knowledge`: for the gateway listener and the SPIRE manifests.
- `tdd`: for the attack cases (no socket in the agent container, a forged label, a call without a certificate).
- `research`: for the JWT route through iron-proxy if the owner wants it.
- `asd-ste100` and `pr`: for each text and each PR body.
