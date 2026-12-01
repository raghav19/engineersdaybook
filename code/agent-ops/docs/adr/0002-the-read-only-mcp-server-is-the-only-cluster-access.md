---
status: accepted
---

# The read-only MCP server is the only cluster access

The LLM reads logs, events and alert text from the cluster. This text is untrusted. The agent must read the cluster without the power to change it.

## Decision

- The agent has no Kubernetes RBAC and no kubeconfig. Only `kubernetes-mcp-server` reads the API.
- The server runs in `read_only` mode with the toolsets `core` and `observability/metrics`.
- Its ClusterRole allows get, list and watch on named kinds. Secrets are not in the role, and the server also denies them.
- The agent reaches the server over HTTP at `/mcp` on port 8080, inside the cluster.

## Considered options

- **A read-only kubeconfig in the agent.** The agent would hold an API credential. A bug or a prompt injection could use it without the MCP server.
- **The Flux MCP server.** The ClusterRole of `kubernetes-mcp-server` already reads the Flux kinds. A second server adds no new view.

## Consequences

- A kind that is not in the ClusterRole is invisible to the diagnosis. Add the kind to the role when a diagnosis needs it.
- A prompt injection can at worst shape a bad fix PR. `check_fix` and the human review stand before the cluster.
- The manifest of the server is `platform/addons/mcp/kubernetes-mcp-server.yaml`.
