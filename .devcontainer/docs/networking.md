# Networking of the agent sandbox

## The idea

- The agent must not reach the Internet or the host directly.
- It gets out only through its proxy.
- A Docker internal network gives this: a container on it has no route out.
- The proxy is on two networks: the internal network and the Compose network `default`.
- nono does not change the network. An agent in nono uses the same proxy as your shell.
- The BuildKit socket of the host is not a network. A build and its base-image pull go from the host `buildkitd`, not through the proxy: [ADR 0005](adr/0005-host-buildkit-for-your-shell.md).

## The picture

[![The Docker networks, the proxy on two networks and the blocked routes](diagrams/network.png)](diagrams/network.svg)

## The cast

On the host:

| Part | Job |
|---|---|
| Network `sandbox` | Internal, 10.200.0.0/29. The agent and the proxy. |
| Network `default` | The Compose bridge. Only the proxy. Its way to the Internet. |

The containers:

| Container | Job |
|---|---|
| agent, 10.200.0.3 | `runc`. Sends each request to 10.200.0.2:18080. |
| proxy, 10.200.0.2 | `runc`. Ends TLS and swaps the tokens. |

## The flow

- Each request: [Egress request flow](flows.md#egress-request-flow) and [Request decision flow](flows.md#request-decision-flow).

## The addresses

The internal network is a /29, a block of 8 addresses. The gateway takes the first host address, the proxy the next one, and the agent the one after it.

## Why the design looks like this

- `internal: true`: the network has no route to the Internet.
- `inhibit_ipv4`: the bridge has no IPv4 address on the host, so a container cannot reach the host.
- Fixed IPs: `HTTPS_PROXY` and `tunnel_listen` name the proxy by its IP.
- 10.200.0.0/24: this range overlaps no other range on this host.

## Lifetimes

- `docker compose -p sandbox down` removes the networks. `devcontainer up` makes them again.
- The addresses on the internal network are fixed. Docker picks the address of the proxy on `default` from its pool.

## The k3s API

The agent reads the k3s cluster through the agent proxy. The sandbox holds a placeholder token. The proxy replaces it with the real token (`KUBE_TOKEN`, from Bitwarden) for the name `kubernetes` only.

| Part | What it does |
|---|---|
| `extra_hosts` in `compose.yaml` | Points the name `kubernetes` to the host gateway. k3s listens there on port 6443. |
| `init.sh`, mount and `SSL_CERT_DIR` in `compose.yaml` | `init.sh` copies the CA of k3s from `/etc/rancher/k3s/k3s.yaml`. The proxy then trusts the CA of k3s, and the system CAs. Without k3s, the proxy starts with no k3s CA. |
| Deny list in `policy/agent.yaml` | Has no entry for `172.16.0.0/12` (the Docker networks). The host gateway `172.17.0.1` is in this range. |
| Rules in `policy/agent.yaml` | Allow `CONNECT`, and `GET` and `HEAD` for the Kubernetes API paths. A write gets `403`. |
| ClusterRole `sandbox-reader` | Limits what the token can read. It has no Secrets and no write verbs. |

Limits to know:

- The agent has no direct route to the host. The proxy connects for the agent after the allowlist accepts the request.
- The allowlist is default deny. A request to an IP address gets `403`.
- The deny list no longer covers the Docker networks. Only a name that resolves into them can use this. Today that is `kubernetes`.
- The proxy cannot match a port. A rule for `kubernetes` matches every port of the host gateway. The path rules limit the other ports. `/metrics` also matches the node exporter on port 9100.

The kubeconfig is `configs/kubeconfig`, a read-only mount. `KUBECONFIG` in `compose.yaml` points to it, for `kubectl` and for the MCP server. It holds the placeholder, so the agent cannot change the server or the user.

Do these steps once:

1. Flux applies `code/agent-ops/platform/addons/sandbox-access`. On the host, make the token and store it in Bitwarden as `KUBE_TOKEN`: `kubectl -n sandbox-access create token sandbox-reader --duration=2160h`.
2. On the host, run `docker run --rm --add-host=kubernetes:host-gateway busybox getent hosts kubernetes`. The address must be inside `172.16.0.0/12`, usually `172.17.0.1`.
3. If the host runs `ufw`, allow the Docker networks on port 6443: `sudo ufw allow from 172.16.0.0/12 to any port 6443 proto tcp`. Without this rule, `ufw` drops the packets of the proxy and each call waits until it times out.
4. Merge the image update ([Update the agent image](../README.md#update-the-agent-image)). [Restart the sandbox](../README.md#restart-the-sandbox).
5. Check it:
   - `kubectl get namespaces` lists the namespaces. The placeholder alone gets `401`.
   - `kubectl delete pod -n <ns> <pod>` gets `403` from the proxy.
   - `kubectl get secrets -A` gets `403` from the cluster.
   - `curl -sS -m 5 -o /dev/null -w '%{http_code}\n' https://172.17.0.2:6443/api` prints `403`. The allowlist rejects an unlisted host.
   - `curl -sS -m 5 https://kubernetes:9100/metrics` shows the port limit. The node exporter answers if it listens on all interfaces. A path outside the list, for example `/`, gets `403`.

   Do not use `kubectl auth whoami` or `kubectl auth can-i`. They send a `POST`, and the proxy refuses it.

The token expires after 90 days, and the API then returns `401`. To rotate it, make a new token, update `KUBE_TOKEN` in Bitwarden, and [restart the sandbox](../README.md#restart-the-sandbox). To see a refused call, run `docker logs sandbox-proxy-1 2>&1 | grep rejected_by`.

## Where each part is in the repo

- `../compose.yaml`: the networks, the fixed IPs and `HTTPS_PROXY`.
- `../policy/agent.yaml`: `tunnel_listen`, the address of the tunnel, and the k3s rules.
- `../configs/kubeconfig`: the kubeconfig with the placeholder token.

## What comes next

- [Flows](flows.md)
- [Security controls](security-controls.md)
