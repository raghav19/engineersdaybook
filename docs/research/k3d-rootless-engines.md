# k3d on rootless Docker and rootless Podman

Question: Does k3d support rootless Docker? Which engine is the safe choice for k3d on this host?
Source: read on 2026-12-25. k3d tag `v5.9.0` (`15dd1e2`): `README.md`, `docs/index.md`, `docs/usage/advanced/podman.md`, `CHANGELOG.md`, `.github/`, `pkg/runtimes/docker/translate.go`. k3d issues and pull requests with "rootless". k3s docs `docs/advanced.md` at `main`, and k3s `pkg/daemons/agent/agent_linux.go` at `v1.37.1+k3s1`. kind `rootless.md` at `main`.
Related: [podman-quadlet-devcontainer](podman-quadlet-devcontainer.md): the sandbox on rootless Podman. k3d stays on rootful Docker in that design, which ADR 0009 of the sandbox replaced.
Related: [rootless-docker-for-the-sandbox](rootless-docker-for-the-sandbox.md): the sandbox on rootless Docker. This note adds the effect on k3d.
Related: [kubernetes-manifest-harness](kubernetes-manifest-harness.md): compares kind and k3d. This note adds the rootless point.
Related: [kubernetes-guardrails-an-admin-cannot-change](kubernetes-guardrails-an-admin-cannot-change.md): root in a k3d node is still the user of the host. This note adds the guardrails.
Related: [k3s-in-a-rootless-container](k3s-in-a-rootless-container.md): plain k3s in containers that are not privileged. The sandbox uses this in place of k3d.

Evidence tags: [doc] upstream docs, [src] upstream source, [issue] a GitHub issue or pull request, [measured] a test on the host, [inference] our conclusion.

## Answer

**The k3d docs do not mention rootless Docker.** They name Docker as the requirement, and describe rootless use only for Podman, which they call experimental. But k3d works on rootless Docker on this host, with no extra flag. [doc] [measured]

| Engine | k3d docs | Known problems |
|---|---|---|
| Rootful Docker | The requirement, 20.10.5 or later. [doc] | None that this note looked for. |
| Rootless Docker | Not mentioned. [doc] Works in a test, see below. [measured] | #585 (2021) and #1317 (2023) are open. The test did not show their errors. [issue] [measured] |
| Rootless Podman | Described, "experimental", tested with 4.3.1. [doc] | Many open issues, for example #1429 (Arch), #1312, #1439, #1178. [issue] |

## Detail

- k3d starts each node with `Privileged = true`. The changelog for user namespaces names `userns-remap` (#1442), not rootless Docker. [src] [doc]
- No file in `.github/` of k3d contains "rootless" or "podman", so CI does not appear to test them. [src] [inference]
- The docs give this flag for rootless Podman on macOS: `--k3s-arg '--kubelet-arg=feature-gates=KubeletInUserNamespace=true@server:*'`. [doc] Rootless Docker needs it for k3s 1.35.5, and not for k3s 1.37.1. [measured]
- k3s sets the same feature gate in its own rootless mode, and calls that mode experimental. [src] [doc] It does not support more than one node there. [doc]
- In #585, k3s stopped with "failed to find cpu cgroup (v2)". The host must delegate `cpu` and `cpuset`. [issue] [doc]
- **kind is different.** Its docs support rootless Docker since kind 0.11.0. [doc]

## k3d on rootless Docker, local test

Run on 2026-12-25 with Docker 29.10.1, `dockerd-rootless.sh` of the tag `docker-v29.10.1`, RootlessKit 3.3.0 with `pasta`, systemd 262, k3d v5.9.0 and `rancher/k3s:v1.37.1-k3s1`. The daemon was temporary, with its own socket and data folder. [measured]

| Check | Result |
|---|---|
| `k3d cluster create`, one node, no load balancer | Pass, 7 s with the image present. The node is `Ready`. |
| `k3d cluster create` with the load balancer and `--api-port 6443` | Pass. The API answers on host port 6443. |
| A pod | Runs. |
| Host uid of k3s | 1000, your user. An escape from the privileged node lands as your user, not as root. |
| A container calls the API through `host-gateway` (`172.16.0.2`), with `--cidr=172.16.0.0/24` and the host loopback open | Pass, `401`. This works for a cluster on the same daemon and for a cluster on rootful Docker. |
| The same call from an internal network | No connection, as intended. |
| `rancher/k3s:v1.35.5-k3s1`, the default of k3d v5.9.0 | Fails: `failed to create kubelet: open /dev/kmsg: operation not permitted`. |
| The same image with the feature gate `KubeletInUserNamespace=true` | Pass, 14 s. |

- Set `DOCKER_HOST` and `DOCKER_SOCK` to the rootless socket.
- The first tries failed because the image pull took longer than the `--timeout` of the test. This was not a k3d problem.
- The system pods, for example CoreDNS and Traefik, did not finish their image pulls before the test ended. Cluster DNS, Ingress and a cluster with more than one node are not tested.

## The sandbox on Podman with k3d on rootful Docker

A test of the draft on 2026-12-25, with k3d v5.9.0 and `rancher/k3s:v1.37.1-k3s1`. The token was fake. [measured]

- The agent in rootless Podman reached the API of k3d through iron-proxy at `https://kubernetes:<port>`. The API answered `401`, so TLS and the network path work.
- The proxy trusted the CA from `~/.kube/config`. The k3d certificate holds the name `kubernetes`.
- The proxy blocked a `POST` with `403`.
- k3d uses a random host port. `--api-port 6443` makes it fixed.

## Not checked

- k3d on rootless Podman on this host. One try stopped early and gave no result.
- A k3d API call with a real token.
