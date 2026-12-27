---
status: accepted
---

# An optional k3s test cluster in its own containers

The agents need a cluster to test an addon before a PR. The sandbox gets an optional k3s cluster: one server and one worker, each in one container. The agents are admin. This replaces the read-only access to k3s on the host.

## Decision

- **Optional and separate.** `k3s/compose.yaml` is its own Compose project. The sandbox starts the same with and without it. A reboot does not start it.
- **Plain k3s, not k3d.** Each node is one container on rootless Docker.
- **The container is the boundary, not a rule in the cluster.** The nodes are not `privileged`. k3s runs as a uid that owns no host file.
- **No limit in the cluster.** An agent can use each pod, volume and addon that does not change the kernel.
- **The agent reaches the API directly,** on an internal network that has only the agent and the server. The agent gets the admin certificate. The proxy is not on this network.
- **The images stay on your disk.** Each node has a volume for its image store, and a wipe keeps it. `just cluster-clean-images` deletes the images that are not in use.
- **Only rootless Docker.** On rootful Docker, k3s would run as your user. `just cluster-up` refuses it.

## Why

- **Addons install as on a remote cluster.** Prometheus needs host access in its node, and a policy such as Pod Security `baseline` refuses it.
- **Few parts.** One small folder and three short recipes. The k3s settings are in normal k3s config files. The proxy has no setting for the cluster.
- **Small.** The two nodes can use 4 GiB at most. The limits are in `k3s/compose.yaml`.

## Considered options

- **k3d on the host.** It always makes `privileged` nodes in the user namespace of Docker, with no setting to change it. Root in a node is then your user, and it can open the host devices. It needs rules in the cluster, and they stop addons.
- **k3d in a container with its own Docker.** It works, but it has one more Docker daemon and one more image store.
- **The installer `get.k3s.io` on the host.** It installs k3s as root on your machine, and the pods then run directly on it.
- **The image `docker:dind-rootless` for the nodes.** It has the necessary tools, but also a Docker that nothing uses.
- **Only Compose settings, with no `node.sh`.** k3s needs writable cgroups, and rootless Docker refuses the option for it. A `pre_start` hook runs in another container, so it does not help.
- **More steps in `node.sh`.** We removed a firewall rule, a memory limit for the kubelet, a loop that deletes old images, and a reset with `kubectl`. The owner prefers a small script.
- **k3s in the agent container.** The agent container would need more privileges, and each sandbox start would get slower.
- **One node.** It uses about 200 MB less. The owner wants a worker, as in a real cluster.
- **A registry as the image cache.** It needs one more container and a mirror entry for each registry. It also has no rule for one version.
- **The API through the agent proxy.** The proxy would hold the certificate and log each request. It needs more settings, and the certificate opens only this test cluster.

## Consequences

- **An agent can go around the proxy with a pod.** Pods have open Internet, and the proxy does not see it. Do not put a real secret in the cluster.
- **A pod can reach your local network and your router.** The owner accepts this risk to keep the setup small. A firewall rule in the node container blocked it in our tests.
- The nodes share the kernel of the host. A kernel bug can open a way out. A virtual machine would stop that.
- k3s needs `SYS_ADMIN`, `NET_ADMIN` and no seccomp profile in its container. Both capabilities count only in the user namespace of rootless Docker.
- **The k3s docs call [rootless mode](https://docs.k3s.io/advanced#running-rootless-servers-experimental) experimental, and do not support more than one node in it.** `k3s/node.sh` does not use `k3s --rootless`: it starts `rootlesskit` with its own options. Two nodes work in our tests, but a k3s update can break them. Test a new k3s version before you merge it.
- An addon that changes the kernel, such as Cilium, does not work.
- The agent and k3s have the same host uid, 100999. Only the namespaces of the containers keep them apart.

Research: [k3s in a container on rootless Docker](../../../docs/research/k3s-in-a-rootless-container.md) and [Guardrails for a k3d cluster](../../../docs/research/kubernetes-guardrails-an-admin-cannot-change.md). Tracking issue: #826.
