# k3s in a container on rootless Docker

Question: how do we run 2 k3s nodes on rootless Docker with no `privileged` container? An AI agent must be cluster admin and install normal addons.
Source: tests on 2026-12-27 with k3s `v1.37.4+k3s1` and rootless Docker 29.10.1 (pasta, cgroup v2, kernel 7.3). The tests of the settings table used the tools of `docker:29.10.2-dind-rootless`. The final node image has the same settings on Alpine 3.25 with rootlesskit 3.1.0. The k3s docs `docs/advanced.md` at `main`. The k3d source at `v5.9.0`. A tag shows the evidence: `[doc]`, `[src]`, `[measured]` or `[inference]`.
Related: [kubernetes-guardrails-an-admin-cannot-change](kubernetes-guardrails-an-admin-cannot-change.md): the other way, with rules in the cluster. Those rules refuse addons that need the node, for example the node exporter.
Related: [k3d-rootless-engines](k3d-rootless-engines.md): k3d on rootless Docker. This note adds why the limits do not fit on k3d.

## Answer

Run k3s under `rootlesskit`, as uid 1000 of a container that has `SYS_ADMIN`, `NET_ADMIN`, no seccomp profile and no path masks. The files are in `.devcontainer/k3s/`. The container is the boundary, so the cluster needs no rule.

## What the k3s docs say

- Rootless mode is experimental. "Multi-node rootless clusters, or multiple rootless k3s processes on the same node, are not currently supported." [doc: [Advanced options](https://docs.k3s.io/advanced#running-rootless-servers-experimental)]
- We do not use `k3s --rootless`. `node.sh` starts `rootlesskit` with its own options and starts normal k3s in it. Each node has its own container, address and pod network. Two nodes work. [measured]
- A k3s update can break this. Test each new version. [inference]

## Why not k3d

- k3d sets `Privileged = true` and `UsernsMode = "host"` for each node, with no setting to change it. [src: [`translate.go` v5.9.0](https://github.com/k3d-io/k3d/blob/v5.9.0/pkg/runtimes/docker/translate.go)]
- Root in a container of rootless Docker is the user of the host. So root in a k3d node is that user. [measured]

## What a node needs

We removed one setting at a time and started a new cluster. [measured]

| Setting | Without it |
|---|---|
| `systempaths=unconfined`, `--cgroupns`, `--evacuate-cgroup2=init`, `--copy-up=/run`, `chown` of `/var/lib` and `/var/log` | A node does not start |
| The mount `/sys:/mnt/sys` | A privileged pod fails: `error mounting "sysfs"` |
| `--utsns`, `--ipcns` | A pod with `hostNetwork` or `hostIPC` fails |
| `mount --make-rshared /` | The node exporter fails |

- The address of the container must equal the address inside `rootlesskit` (`--cidr`). Otherwise a pod with `hostNetwork` has an address that the other node cannot reach. [measured]
- The kubelet reads the memory of the host, not the limit of the container. `eviction-hard` with the difference makes it respect the limit. `.devcontainer/k3s/` does not set it. [measured]
- The k3s server grew to 1.3 GiB while many CRDs installed. `GOMEMLIMIT` stops this. [measured]
- `kubectl wait --for=create` with two names stops at once when both are missing. With one name it waits. kubectl 1.37.4. [measured]

## The boundary

From a privileged pod with the disk, the network and the processes of its node, on each of the two nodes: [measured]

- With a firewall rule in the container, the loopback of the host, the LAN, the router, the agent and its proxy are blocked. Each target answered a control container at the same time. `.devcontainer/k3s/` does not have this rule: ADR 0011.
- No device of the host is visible, and `mknod` is refused. The cgroups of the host user and the switches in `/sys` and `/proc` are read-only.
- The k3s user cannot change such a rule. It is in the network namespace of the container, and k3s runs in another one.
- Without the rule, a pod reached the LAN and the router. It reached the loopback of the host only through the setting `DOCKERD_ROOTLESS_ROOTLESSKIT_DISABLE_HOST_LOOPBACK=false`, which was on in this test. A pod on the server also reached the agent container.

What stays open: the kernel is shared, and pods have open Internet. [inference]

## Images that outlive the cluster

- The image store of containerd works on its own volume, through a link from `/var/lib/rancher/k3s/agent/containerd`. A new cluster on an old store starts and uses its images. [measured]
- Kubernetes removes unused images by disk space, or by age with `imageMaximumGCAge`. The age resets when the kubelet restarts. No setting keeps one version of each image. [doc: [Garbage collection](https://kubernetes.io/docs/concepts/architecture/garbage-collection/)]
- The [embedded registry mirror](https://docs.k3s.io/installation/registry-mirror) of k3s shares images between the nodes. It does not keep them after a wipe. [doc, inference for the wipe]

## Memory

| | Server | Worker |
|---|---|---|
| Idle, process memory | 686 MiB | 162 MiB |
| Flux, cert-manager, CloudNativePG with one database, kube-prometheus-stack with Grafana, k6-operator, Bookinfo | 938 MiB | 1995 MiB |

All measured. The limits were 1280 MiB and 2816 MiB, with no OOM kill. One k3d node used 738 MiB idle, and one k3s node 680 MiB.
