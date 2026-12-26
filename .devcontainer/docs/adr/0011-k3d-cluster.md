---
status: accepted
---

# An optional k3d cluster, with admin access through the proxy

The sandbox can use a local k3d cluster of 3 nodes on the host. The agents are admin. This replaces the read-only access to k3s on the host.

## Decision

- **Opt-in.** `just cluster-up` creates the cluster and `just cluster-down` deletes it, on the host. Without it, the sandbox works and has no cluster.
- **A normal k3d cluster.** It runs next to the devcontainer, not in it. Pods have open Internet.
- **Two guardrails in `k3d.yaml`.** The Pod Security level `baseline` refuses each pod that gets access to its node. A small policy locks the level. The API server reads both from disk, so an admin cannot change them. The nodes have no route to private addresses.
- **The sandbox cannot delete the cluster.** Only Docker on the host can, and the sandbox has no Docker socket.
- **The API goes through the agent proxy.** The proxy holds the admin token. The sandbox holds a placeholder.
- **Compose declares the network of the API.** Only the proxy and the API load balancer of k3d are on it. The nodes and the agent are not.

## Why

- **Full access, no token in the sandbox.** `just cluster-up` makes a new token. Bitwarden holds none.
- **No host access.** The proxy reaches the cluster on a Docker network, so it does not need the host loopback.
- **Few parts.** One config file and two recipes.

## Considered options

- **The proxy on the network of the nodes.** One command less, but a privileged pod can use the tokens of the agent proxy.
- **Create the cluster at the start of the devcontainer.** Each start is slower, the cluster uses memory on days without Kubernetes, and a broken cluster can stop the sandbox.
- **A closed network for the cluster.** Pods have no way out, so an admin cannot go around the proxy. It needs a second proxy for the images and a route script for the nodes. The owner rejected it: too many parts.
- **Pod Security labels, policies or Kyverno as objects in the cluster.** An admin can delete them.
- **The Pod Security level `restricted`.** It also refuses root in a container, so many public images do not start.
- **A start script for `dockerd`** that hides the host devices and the private networks from all containers. It also holds if a pod gets into its node. The owner rejected it: a change to the Docker daemon for one optional cluster.
- **The admin kubeconfig in the sandbox.** The agent can read the credential, and the proxy logs no request.
- **k3d in the devcontainer.** It needs Docker in Docker and more privileges.

## Consequences

- The cluster has no persistent storage and no `LoadBalancer`, because both need access to the node.
- The guardrails are the only wall between a pod and a node. Root in a node can open devices of your user, such as the virtual keyboard.
- **An agent can go around the proxy with a pod.** The cluster has no token of the sandbox, but a pod can send out data that the agent puts in it.
- Live commands such as `kubectl logs -f` and `kubectl rollout status` can hang: iron-proxy 0.65.0 sends a stream at once only for `text/event-stream`. The next release has a fix.
- `just cluster-up` runs `docker network connect`, because k3d puts all its containers on one network. On one network with the nodes, a privileged pod opened a connection through the agent proxy in a test.

Research: [Guardrails for a k3d cluster](../../../docs/research/kubernetes-guardrails-an-admin-cannot-change.md). Tracking issue: #826.
