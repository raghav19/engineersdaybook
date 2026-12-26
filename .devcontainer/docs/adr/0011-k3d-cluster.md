---
status: accepted
---

# A local k3d cluster behind the proxy

The sandbox has a local k3d cluster of 2 nodes, if k3d is on the host. The agents are admin. This replaces the read-only access to k3s on the host.

## Decision

- **The API goes through the agent proxy.** The proxy holds the admin token. The sandbox holds a placeholder.
- **The cluster has a closed network.** It has no route to the Internet, to the host or to the agent container.
- **A second proxy gets the images.** `registry-proxy` lets the k3d nodes reach three registries. It checks only the host name, so it needs no CA on the nodes and holds no token.
- **Optional.** `initialize.sh` starts the cluster if it finds k3d. It has no other switch. It skips the cluster on rootful Docker.

## Why

- **Full access, no token in the sandbox.** `initialize.sh` makes a new token at each start. Bitwarden holds none.
- **No way around the proxy.** An admin can start any pod. With an open network, that pod could send data anywhere.
- **Pods do not get the tokens of the agent.** The placeholders are public in this repo. If a pod could reach the agent proxy, a bad image could use GitHub and Claude as the agent.
- **No host access.** The proxy reaches the cluster on a Docker network. The proxy no longer needs the host loopback.

## Considered options

- **A cluster on the network of the agent, with the admin kubeconfig in the sandbox.** The agent can read the credential, and the proxy logs no request.
- **A normal k3d cluster on the host network.** A pod can reach the whole Internet.
- **k3d in the devcontainer.** It needs Docker in Docker and more privileges.

## Consequences

- An app that calls an outside service does not work in the cluster.
- `kubectl logs -f` is late: iron-proxy 0.65.0 sends a stream at once only for `text/event-stream`.
- The host has no `kubectl` access. Use the sandbox, or `docker exec k3d-sandbox-server-0 kubectl`.
- Both proxies set `net.ipv4.ip_forward` to 0. Without it, a pod with network rights could use them as a router.

Tracking issue: #826.
