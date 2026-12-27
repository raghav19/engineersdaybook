---
status: accepted
---

> On 2026-12-26 we removed BuildKit from the sandbox: [ADR 0005](0005-host-buildkit-for-your-shell.md). The parts on the BuildKit socket below describe the old state.

> On 2026-12-25 [ADR 0008](0008-rootless-podman-quadlet-proxy.md) replaced this decision. On the same day [ADR 0009](0009-rootless-docker-again.md) made it valid again, with changes.

> On 2026-12-27 [ADR 0011](0011-k3s-test-cluster.md) replaced the parts on k3s below. The drop-in for `docker.service` and `daemon.json` are gone.

# Rootless Docker for the sandbox

The sandbox moves from rootful Docker to rootless Docker on `runc`. Compose, the devcontainer CLI and VS Code Dev Containers stay. A container escape then lands on a subuid that owns no host file. A `runc` bug lands as your user, not as root. The `docker` group, which is root on the host, goes away. This decision replaces the rootful Docker part of [ADR 0002](0002-compose-over-quadlet.md) and the section "The uid of the socket" of [ADR 0005](0005-host-buildkit-for-your-shell.md).

## Decision

- Rootless Docker on `runc`, with the default RootlessKit network driver: `slirp4netns` if it is installed, else `pasta` (changed on 2026-12-25). The host files are in `.devcontainer/host/`.
- **Fixed subuid range.** The host setup writes the range `100000:65536` to `/etc/subuid` and `/etc/subgid`. The host uids are then fixed:

  | Container | Container uid | Host uid |
  |---|---|---|
  | `agent` | 1000 | 100999 |
  | `proxy` | 10001 | 110000 |
  | `secrets-cleanup` | 10002 | 110001 |

- **The path to k3s.** The drop-in for `docker.service` opens the host loopback and sets the RootlessKit flag `--cidr=172.16.0.0/24`. `daemon.json` sets `host-gateway-ip` to `172.16.0.2`. The host `127.0.0.1:6443` is then at `172.16.0.2`. This address is in `172.16.0.0/12`, and `policy/agent.yaml` does not deny that range. `extra_hosts` and the deny list do not change.
- **The BuildKit socket.** A drop-in for `buildkit.service` runs `setfacl` with `ExecStartPost` at each start. It gives host uid `100999` `x` on the socket folder and `rw` on the socket. The drop-in holds the number. `init.sh` compares it with `getsubids` and stops if they differ.
- **Admin access to k3s.** The real token behind the placeholder is the token of the ServiceAccount `sandbox-admin`. A ClusterRoleBinding gives it `cluster-admin`. The proxy allows all verbs for `kubernetes`.

## Why

- **Limits:** ADR 0002 rejected rootless because a systemd scope failed under gVisor. On `runc`, rootless Docker enforces `cpus`, `mem_limit` and `pids_limit` with cgroup v2 and systemd delegation.
- **Container escapes:** the `runc` advisories say that rootless containers "entirely mitigated" CVE-2025-52881. User namespaces block most of CVE-2025-31133 and CVE-2025-52565.
- **Speed:** each process still starts on `runc`. The traffic from the agent to the proxy stays in the kernel. Only the traffic from the proxy to the Internet goes through the network driver.
- **Fixed range:** a systemd unit cannot calculate a uid. With a fixed range, each host file holds a plain number.
- **`--cidr`:** by default the host loopback is at `10.0.2.2`. The proxy denies `10.0.0.0/8`. The new range needs no change to the policy.
- **The `.2` address:** with `pasta` and with `slirp4netns`, the host loopback is at the gateway address `.2`. A test on 2026-12-25 showed it for `pasta`. `gvisor-tap-vsock` uses another address. Docker selects it only if the other drivers are absent.
- **The BuildKit folder:** `compose.yaml` mounts the folder, and `buildkitd` makes it with mode `0770`. An ACL on the socket alone gives `EACCES`. The unit is `Type=notify`, so `ExecStartPost` runs after the socket exists.

## Considered options

- **Rootless Podman with `keep-id`.** An escape lands as your user. Podman uses `tmpcopyup` by default. Netavark has no `inhibit_ipv4`. VS Code does not officially support Podman.
- **`userns-remap` on rootful Docker.** The root daemon stays. The setting applies to the whole daemon and turns off the containerd image store.
- **Sysbox or Kiri.** Each one needs a root daemon. Kata needs `/dev/kvm`. gVisor starts each process slowly ([ADR 0003](0003-nono-on-runc.md)).
- **The host LAN address for k3s.** DHCP can change it, and the proxy denies `192.168.0.0/16`.
- **A script that calculates the subuid at each BuildKit start.** It works on each host, but it hides the number.
- **`user: 0` for the agent.** The agent becomes your host user and owns the clone and the socket.
- **kind on rootless Docker for admin access.** An escape lands as your user, not as root. Rejected: k3s is already installed and uses less memory.
- **A read-only token and one scratch namespace with write access.** The owner wants admin access for quick deploy tests.

## Consequences

- An escape through a privileged pod on k3s lands as root on the host. The owner accepts this risk. To stop the access, delete the ServiceAccount `sandbox-admin`.
- Each container on a network that is not internal can reach each host loopback port. Today only the proxy is on such a network.
- Rootless Docker has no AppArmor. The host has no active AppArmor profile.
- The rootless daemon has its own store. Move the volumes `sandbox-home` and `sandbox-cache` one time, and pull the images again.
- The `ufw` rule for `172.16.0.0/12` is not necessary.
- If `/etc/subuid` changes, the number in the BuildKit drop-in is wrong. `init.sh` then stops the start.
- An escape as your user can read the real tokens in `$XDG_RUNTIME_DIR/sandbox-secrets`.

Research: [rootless-runtime-for-sandbox](../../../docs/research/rootless-runtime-for-sandbox.md), [rootless-docker-for-the-sandbox](../../../docs/research/rootless-docker-for-the-sandbox.md), [sandbox-least-privilege-kubeconfig](../../../docs/research/sandbox-least-privilege-kubeconfig.md). Tracking issue: #774.
