# A rootless container runtime for the agent sandbox

Question: Can the agent sandbox (`.devcontainer/compose.yaml`, `devcontainer.json`) move from rootful Docker to a rootless runtime? Can it keep Docker Compose, the devcontainer CLI and VS Code Dev Containers? What does each feature of `compose.yaml` need on rootless Docker? How do rootless Docker, rootless Podman, `userns-remap`, Sysbox, gVisor, Kata, crun and Kiri compare on security, speed and convenience? Which option do we recommend, with which host prerequisites and repo changes?
Source: read on 2026-12-19. Local repo state: `main` at `45d8e31`. docker/docs `main` at `093ee5b` (`content/manuals/engine/security/rootless/` `_index.md`, `tips.md`, `troubleshoot.md`, `uid-gid-mapping.md`. `userns-remap.md`. `network/drivers/bridge.md`. `release-notes/29.md`). moby/moby `master` at `a59bf47` (`contrib/dockerd-rootless.sh`, `docs/reference/dockerd.md`, `api/types/mount/mount.go`). Latest release `docker-v29.10.2` (2026-12-10). docker/cli `master` (`docs/reference/commandline/container_run.md`). rootless-containers/rootlesskit `main` at `6906f32` (`docs/network.md`). Latest release `v3.4.0` (2026-12-02). systemd `units/user@.service.in` at `v252` and `v263`. runc GitHub security advisories (API, latest `v1.6.1`, 2026-12-18). crun README and security advisories (latest `1.32`, 2026-12-18). containers/podman `main` at `cbf0d1e` (`docs/source/markdown/options/userns.container.md`, `mount.md`, `opt.md`, `internal.md`). Latest release `v6.2.1` (2026-11-24). microsoft/vscode-docs `main` at `21b0759` (`remote/advancedcontainers/docker-options.md`, `add-nonroot-user.md`). nestybox/sysbox `master` at `f1c8b73` (README, CHANGELOG `0.7.2` of 2026-11-22, `docs/user-guide/limitations.md`, `docs/distro-compat.md`). google/gvisor `master` at `caae24c` (`g3doc/user_guide/rootless.md`). Latest release `release-20261214.0`. kata-containers `main` at `a209687` (`docs/how-to/how-to-run-rootless-vmm.md`, `how-to-run-docker-with-kata.md`). Latest release `4.5.0`. nolabs-ai/nono `main` at `2568fb9` (`docs/cli/usage/troubleshooting.mdx`). Latest release `v0.84.0`. Docker Compose latest release `v5.8.1`. Kiri: libracoder/kiri `main` at `e4f744e` (README, `docs/features.md`, `docs/fix-registry.md`, `docs/kubernetes-node.md`, `crates/kiri/src/daemon/mod.rs`, the GitHub security advisories), read by a second agent on 2026-12-19. Measurements in the running agent container on 2026-12-19 (the container shares the host kernel). The proxy blocked `docs.podman.io`, `gvisor.dev`, `code.visualstudio.com`, `containers.dev` and `docs.runkiri.com`. This note uses the source repos of those docs.
Related: [rootless-docker-host-files](rootless-docker-host-files.md): adds the unit names of `docker-rootless-extras`, the `Delegate=` line of the Docker docs and the `host-gateway-ip` migration. It agrees with the host prerequisites of section 4.
Related: [podman-quadlet-devcontainer](podman-quadlet-devcontainer.md): corrects two points about rootless Podman (2026-12-25). `--userns=host` avoids `keep-id`, so the agent becomes a subuid as on rootless Docker. `Internal=true` with `DisableDNS=true` gives a bridge with no address, as `inhibit_ipv4` does. It agrees on the VS Code support and on CVE-2026-133553.

Evidence tags: [doc] upstream docs, [src] upstream source, [advisory] a GitHub security advisory, [measured] read in this sandbox, [repo] this repo, [note] an older research note, [inference] our conclusion.

## Answer

Recommend **rootless Docker** (Docker Engine 29.10, RootlessKit 3.4, `runc`, the systemd cgroup driver, `overlay2` or the containerd overlayfs snapshotter). It keeps the `docker` CLI, Docker Compose, the devcontainer CLI and VS Code Dev Containers with no change of tool. Each key of `compose.yaml` has a rootless path. Four parts need work:

1. The file owners of the secret ACLs.
2. The path to the host k3s API.
3. The permission of the BuildKit socket.
4. A move of the named volumes.

Rootless Docker maps container uid 0 to your host user, and container uid n to `subuid + n - 1`. Docker has no `keep-id` and no idmapped bind mount. For this sandbox that is a security gain: the agent (uid 1000) and the proxy (uid 10001) become subuids that own no host file. An escape by a container process then lands as an unprivileged subuid, not as your user, and not as root. A bug in `runc` itself lands as your user, not as root.

Speed stays about the same as today. Process starts and file IO use the same kernel paths. The agent-to-proxy hop stays a kernel bridge. Only the proxy-to-Internet hop goes through a user-mode network stack. Upstream measured 8 to 32 Gbit/s for it at MTU 65520. That is far above the speed of the Internet link.

## 1. The features of `compose.yaml` on rootless Docker

| Feature in `compose.yaml` | Works rootless? | What it needs | Evidence |
|---|---|---|---|
| Daemon as a user service | Yes | `systemctl --user` unit, `loginctl enable-linger`, `newuidmap`/`newgidmap`, at least 65,536 subuids and subgids. A system-wide unit with `User=` is not supported. | [doc] `_index.md` Prerequisites, `tips.md` Daemon |
| Arch prerequisite | Yes on this host | Arch needs `kernel.unprivileged_userns_clone=1`. The host has `1`. | [doc] `troubleshoot.md` Arch tab. [measured] `/proc/sys/kernel/unprivileged_userns_clone` = `1` |
| Arch packages | Yes | `docker` and `rootlesskit` are in Arch `extra`. `docker-rootless-extras` (AUR) ships `dockerd-rootless.sh` and the user units. | [note] [readme-audit-2026-11](readme-audit-2026-11.md) |
| `mem_limit`, `memswap_limit`, `pids_limit`, `cpus` | Yes | cgroup v2 and the systemd driver. `docker info` must show `Cgroup Driver: systemd`, not `none`. With `none`, Docker ignores the flags with no error. The Docker doc says that systemd delegates only `memory` and `pids` "typically". systemd `v252` and `v263` ship `Delegate=pids memory cpu` in `user@.service`, so `cpus` also works with no drop-in. A user dbus session is needed. | [doc] `tips.md` Limiting resources, `troubleshoot.md` "docker run errors". [src] systemd `units/user@.service.in`. [measured] `cgroup2fs` |
| `internal: true`, `inhibit_ipv4`, a fixed `ipv4_address`, a `/29` IPAM subnet | Yes, by design | dockerd makes the bridges and the firewall rules inside the RootlessKit network namespace. Only overlay networks are not supported. The bridge gateway is in that namespace, not on the host. So `inhibit_ipv4` is now a second layer: the host is not on the bridge at all. | [doc] `troubleshoot.md` Known limitations. [inference]. Not run here: spike S1. |
| `network_mode: none` | Yes | Nothing. | [inference] |
| `user: "10001:10001"`, `user: agent` | Yes, with new host owners | Container uid 10001 is host uid `subuid + 10000`. Container uid 1000 is `subuid + 999`. | [doc] `uid-gid-mapping.md` |
| `read_only`, `tmpfs` with `size` and `mode`, `init`, `ulimits: {core: 0}`, `healthcheck`, `depends_on: service_healthy` | Yes | Nothing. A lower rlimit needs no privilege. Docker does not use the `tmpcopyup` mount option (see CVE-2026-151720 below). | [inference]. [advisory] GHSA-xvf6-j2xc-68w3 |
| `cap_drop: [ALL]`, `no-new-privileges` | Yes | Nothing. A capability in rootless mode applies only to resources of the container user namespace. | [doc] `troubleshoot.md` Known limitations |
| Default seccomp profile | Yes | `docker info` shows `seccomp Profile: builtin` and `rootless`. | [doc] `_index.md` |
| AppArmor | Lost, but no loss here | Rootless mode does not support AppArmor. This host has no active AppArmor: `/proc/self/attr/apparmor/current` gives `Invalid argument` in the current rootful container. The sandbox runs without AppArmor today. | [doc] `troubleshoot.md` Known limitations. [measured] |
| Storage driver | Yes | `overlay2` needs kernel 5.11 or later (host: 7.3.8). `fuse-overlayfs` is slow, `btrfs` needs kernel 4.18 or `user_subvol_rm_allowed`, `vfs` copies each layer. The home is on btrfs. The rootful daemon uses the containerd overlayfs snapshotter today. The rootless data root is `~/.local/share/docker` on that btrfs. | [doc] `troubleshoot.md` Known limitations, `tips.md`. [measured] `mount`, `stat -fc %T` |
| Bind mounts from the clone (`./policy`, `./configs`, `./lifecycle`, `../.git`) | Yes, read through "other" bits | Files of your host user appear as owned by `root` in the container. The agent and the proxy read them only through the "other" permission bits. Files with mode `0644` and folders with `0755` work. A `0600` file does not. | [doc] `uid-gid-mapping.md`. [inference] |
| Bind mounts from `$XDG_RUNTIME_DIR` (`sandbox-secrets`, `sandbox-k3s-ca`) | Yes, with new ACL uids | `init.sh` gives ACLs to host uids 10001 and 10002. Rootless needs `subuid + 10000` and `subuid + 10001` instead. `ca.crt` (`0644`) and the k3s CA folder (`0755`) need no change. | [repo] `init.sh` lines 44 to 58. [doc] `uid-gid-mapping.md` |
| An equivalent of Podman `keep-id` or an idmapped bind mount | No | Docker `BindOptions` has no idmap field. Podman says the kernel "does not allow the use of idmapped file systems for unprivileged users", so no rootless engine has it. Use ACLs or the "other" bits. | [src] moby `api/types/mount/mount.go`. [doc] podman `options/mount.md` |
| `extra_hosts: ["kubernetes:host-gateway"]` | Changes | `host-gateway` resolves to the default bridge address. Rootless puts that bridge inside the RootlessKit namespace, so it is not the host. `dockerd-rootless.sh` sets `--disable-host-loopback` by default. Then 127.0.0.1 of the host is closed. Without it, the host loopback is open at `10.0.2.2` (slirp4netns) or `10.0.2.1` (gvisor-tap-vsock). Both are inside `10.0.0.0/8`, which `policy/agent.yaml` denies. Options: set `host-gateway-ip` in `~/.config/docker/daemon.json`, and add a narrow exception to the proxy policy. Spike S2 picks one. | [doc] dockerd "Configure host gateway IP". [src] `dockerd-rootless.sh` lines 23 and 170. [doc] rootlesskit `network.md`. [repo] `policy/agent.yaml` lines 20 to 31 |
| `ufw` rule for k3s from `172.16.0.0/12` | Likely not needed | The user-mode stack opens the host socket as your user. The packet does not come from a Docker bridge. | [inference]. [repo] `docs/networking.md` step 3 |
| Host BuildKit socket folder (`$XDG_RUNTIME_DIR/buildkit`) | Mount works, connect may fail | The mount works. A connect needs write permission on the socket. Today the agent (uid 1000) is the socket owner. Rootless makes the agent `subuid + 999`, so a socket mode such as `0660` refuses it. Spike S3. | [repo] ADR 0005. [inference] |
| Image pull and push | Native speed | `DOCKERD_ROOTLESS_ROOTLESSKIT_DETACH_NETNS` is `true` by default. It "accelerates `docker (pull|push|build)`" because dockerd stays in the host network namespace. | [src] `dockerd-rootless.sh` lines 25 to 27 |
| nono in the agent container | Yes, likely | Landlock needs no privilege. The seccomp user-notification check needs the default seccomp profile to allow seccomp user notifications, `clone` with `CLONE_FILES` and `close_range` or `unshare(CLONE_FILES)`. The same builtin profile applies in rootless mode, and nono works under it today. nono "aborts startup" if a need is not met, so a failure is visible. The Landlock ABI comes from the host kernel (ABI 11 on kernel 7.3) and does not change. | [doc] nono `troubleshooting.mdx` "Running Inside Docker/Podman". [note] [nono-docker-socket-block](nono-docker-socket-block.md). [inference]. Spike S4. |
| Named volumes `sandbox-home`, `sandbox-cache` | Need a move | The rootless daemon has its own data root. Old files are owned by host uid 1000. In the new container, that uid is not mapped to the agent. Re-create the volumes (on-create clones again, you log in again) or copy them with a shift of owners. | [doc] `tips.md`. [inference] |
| SPIRE `docker` attestor (future identity work) | Weaker | On rootless Docker, the daemon socket and the cgroups belong to your user. A process of that uid can forge labels. | [note] [agent-sandbox-container-workload-identity](agent-sandbox-container-workload-identity.md) |

### The network drivers and their speed

RootlessKit network drivers, measured upstream with iperf3 from the child to the parent (2026-07-26): [doc] rootlesskit `network.md`

| Driver | MTU 1500 | MTU 65520 | Note |
|---|---|---|---|
| `gvisor-tap-vsock` | 2.46 Gbit/s | 8.75 Gbit/s | The Docker 29.5 notes call it the new default. Docker packages no longer install slirp4netns. |
| `slirp4netns` | 1.69 Gbit/s | 8.11 Gbit/s | `dockerd-rootless.sh` picks it first if it is installed. |
| `pasta` | 0.24 Gbit/s | 31.9 Gbit/s | Experimental. Port driver `implicit` or `pesto` (Docker 29.8 or later). `dockerd-rootless.sh` picks it second, if `pasta` is installed. The host had pasta on 2026-11-08 (Podman). |
| `lxc-user-nic` | 49.1 Gbit/s | 50.7 Gbit/s | Experimental. Needs a setuid helper and `/etc/lxc/lxc-usernet`. |
| rootful veth | 49.3 Gbit/s | 50.8 Gbit/s | For comparison. |

- `dockerd-rootless.sh` picks the driver in this order: `slirp4netns`, `pasta`, `vpnkit`, `gvisor-tap-vsock`, by what is installed. `DOCKERD_ROOTLESS_ROOTLESSKIT_NET` sets it. It uses MTU 65520 for slirp4netns, pasta and gvisor-tap-vsock by default. [src] lines 13 to 16 and 122 to 146
- `bypass4netns` gives native speed, but it "needs a custom seccomp profile" and is not part of RootlessKit. [doc] `troubleshoot.md` table
- For this sandbox only the proxy-to-Internet hop uses the user-mode stack. The agent and the proxy share one internal bridge in the RootlessKit namespace, so that hop stays in the kernel. The proxy carries API calls, git and package downloads. 8 Gbit/s is far above a home Internet link. [inference]
- Docker 29.5 made `--net=host` reach the real host namespace. The Docker doc warns that this is "not desirable for security reasons". Do not use it. [doc] `troubleshoot.md`

### What the ADR 0002 reason says now

ADR 0002 rejected rootless because "a systemd scope fails with 'Access denied'" for limits. The spike of 2026-11-25 ran that under gVisor (`--systemd-cgroup`) [repo] `docs/handoff/agent-sandbox-devcontainer-compose-2026-11-25.md`. The sandbox now runs on `runc` (ADR 0003). On `runc`, the Docker doc supports `--cpus`, `--memory` and `--pids-limit` in rootless mode with cgroup v2 and systemd [doc]. So the reason does not hold for the current design. gVisor itself now documents `--device-cgroup=best-effort`: a rootless `runsc` "can keep its resource limits" and starts without a device filter [doc] gVisor `rootless.md` "Host device restrictions". Not tested here.

## 2. The CVE classes

The runc advisories give the mitigations. The README `code/rootless-docker/README.md` names three CVEs. The audit of 2026-11 rechecked them [note] [readme-audit-2026-11](readme-audit-2026-11.md).

| Class (example) | Rootful `runc` (today) | `userns-remap` | Rootless Docker or Podman | gVisor | Kata |
|---|---|---|---|---|---|
| Overwrite of the host `runc` binary (CVE-2019-5736) | Escape to root. Default AppArmor and SELinux did not stop it. | Blocked: the binary is owned by real root. | Blocked. | Not affected: no host `runc` in the sandbox path. | Not affected. |
| Leaked fd gives a host cwd (CVE-2024-21626, GHSA-xr7r-f8xq-vfvv) | Host file system as the container uid. uid 1000 there is your host user today. | The escape still lands, as an unmapped subuid. | The escape still lands, as the container uid: your user for container root, a subuid for `agent`. | Not affected. | Not affected. |
| procfs write gadgets, LSM bypass (CVE-2025-52881, GHSA-cgrx-mc8f-2prm) | Escape. "LSMs likely do not provide much protection." | Not stated in the advisory. `runc` still runs as root [inference]. | "Entirely mitigated with rootless containers", because unprivileged `runc` "cannot write to the aforementioned procfs files". | Not affected. | Not affected. |
| Masked-path and `/dev/console` mount races (CVE-2025-31133 GHSA-9493-h29p-rfm2, CVE-2025-52565 GHSA-qw9x-cqr3-wc7r) | Escape. Default AppArmor does not stop CVE-2025-52565. | User namespaces "block most of the most serious aspects". | Same, and "even more protection". | Not affected. | Not affected. |
| `tmpcopyup` symlink race (CVE-2026-151720 GHSA-xvf6-j2xc-68w3, and crun CVE-2026-133553) | Docker does not use `tmpcopyup`. | Docker: not affected. | Docker: not affected. Podman: affected by default (`--read-only` tmpfs). A user namespace "limits the access to host files to what the mapped user has". | Not affected. | Not affected. |
| Host kernel bug | Escape. | Escape. Unprivileged user namespaces add kernel attack surface. | Same. | Blocked by the Sentry, except Sentry bugs. | Blocked by the guest kernel and VMM, except VMM bugs. |

Sources: [advisory] runc GHSA list (API), each "Mitigations" section. [note] [readme-audit-2026-11](readme-audit-2026-11.md) for CVE-2019-5736. [doc] nono `security-model.mdx` for the kernel attack surface of user namespaces.

crun has advisories of the same classes. Examples: CVE-2026-133553 (`tmpcopyup`), CVE-2026-115520 (checkpoint bind mount, the same as runc CVE-2026-119101), CVE-2026-84042 ("rootful krun with passt executes payload ... with root permission") [advisory] crun GHSA list. A switch to crun does not remove a class.

## 3. The alternatives

| Option | Security | Speed (process start, file IO, network) | Compose and devcontainer | Status |
|---|---|---|---|---|
| **Rootful Docker, `runc`** (today) | `docker` group is root on the host. Container uid 1000 is your host user. All `runc` classes above reach root. No AppArmor active on this host. | Baseline: `bash -lic true` about 70 ms (ADR 0003). Native IO. Kernel bridge and NAT. | Full. | Docker 29.10.2. |
| **Rootless Docker, `runc`** (recommended) | No root daemon. The socket gives only your user. `runc` bugs land as your user. Container escapes by `agent` or `proxy` land as subuids. Blocks CVE-2019-5736 and CVE-2025-52881. | Same `runc` and kernel paths for process start [inference]. Native IO with `overlay2`. Agent to proxy: kernel bridge. Proxy to Internet: user-mode stack, 8 to 32 Gbit/s upstream at MTU 65520. | Full. The same `docker` CLI, Compose and devcontainer CLI. Set the `rootless` context or `DOCKER_HOST`. | Docker 29.10.2, RootlessKit 3.4.0. Packages ship the setup tool since Docker 20.10. |
| **Rootless Podman** with `docker compose` on the Podman socket, or `podman-compose` | Like rootless Docker. With `keep-id`, the agent uid *is* your host user: an escape lands as your user. Podman uses `tmpcopyup` by default (CVE-2026-151720 class). | Like rootless Docker. pasta is the default network. | VS Code: "Other Docker compliant CLIs are not officially supported". Set `dev.containers.dockerPath` to `podman`. `podman-compose` 1.6.0 passed all keys of the old spike. Netavark has no `inhibit_ipv4` option: it has `internal`, `isolate`, `no_default_route`. `--userns=auto` fails while a `keep-id` container exists. | Podman v6.2.1. [doc] vscode-docs `docker-options.md`. [doc] podman `opt.md`, `userns.container.md`. [note] [podman-sandbox-runtimes](podman-sandbox-runtimes.md) |
| **Rootful Docker with `userns-remap`** | Root daemon stays. Containers in a user namespace: blocks CVE-2019-5736 and most of CVE-2025-31133 and CVE-2025-52565. | Native. | Daemon-wide. Container uid n is `subuid + n`. The same file-owner problem, no idmap. Breaks `--network=host` and `--pid=host`. The containerd image store "is temporarily not available" with it. The host uses that store today. | ADR 0002 rejected it. [doc] `userns-remap.md`, release notes 29.x |
| **Sysbox** | Always a user namespace, idmapped mounts for bind mounts (kernel 5.12 or later), virtual procfs and sysfs. "Sysbox must run as root", so not with rootless Docker. | Near native [inference]. | A Docker runtime (`--runtime sysbox-runc`). Arch is not in the distro table. | v0.7.2 (2026-11-22) fixed several escape advisories. Docker sponsors it, but it is "not officially supported by Docker", support is "best effort". |
| **gVisor `runsc`** | Blocks host kernel bugs and all `runc` classes. | Process start about 10 times slower (ADR 0003: 550 ms against 50 ms). | Docker runtime. Rootless: method 2 (Docker or Podman create the user namespace). | `release-20261214.0`. ADR 0003 left it for speed. |
| **Kata** | A guest kernel per sandbox. | VM start per container. | Docker is not a supported container manager since Kata 2.x. The rootless VMM mode drops privileges only for the VMM: "The Kata shim and `virtiofsd` still run as `root`". Needs `/dev/kvm`. Breaks the shared builder socket. | 4.5.0. [doc] kata `how-to-run-rootless-vmm.md`, `how-to-run-docker-with-kata.md`. [note] [microvm-vs-gvisor-agent-sandbox](microvm-vs-gvisor-agent-sandbox.md) |
| **crun in place of runc** | Same classes (see the crun advisories). | crun README: 100 runs of `/bin/true` in 1.69 s against 3.34 s for runc, so about 17 ms less for each container create. No effect on a process start inside a running container. | A Docker `runtimes` entry. | crun 1.32. Optional. Not needed. |
| **Kiri** (`libracoder/kiri`) | A rootful daemon. It refuses euid other than 0. The `kiri` group is root-equivalent. Isolation is the `runc` class: namespaces, Docker default capabilities and seccomp, AppArmor `kiri-default`. Its own code replaces `runc`, so the `runc` CVEs do not apply. But Kiri published 23 advisories of its own (1 critical, 7 high) from 2026-11-19 to 2026-12-04. | Project numbers only (Ubuntu 24.04): `run --rm alpine true` 188 ms against 697 ms for Docker. Bind-mount read 3851 against 1307 MB/s. | Serves the Docker Engine API, so `docker --context kiri compose up` works. It is not an OCI runtime, so Compose `runtime:` does not apply. No devcontainer docs. | v0.3.3 (2026-12-14), about 7 weeks old, one main maintainer, no outside audit. Apache-2.0. Does not meet the rootless goal. |

### Kiri

The owner named a "kiri runtime". A second agent identified it on 2026-12-19 from primary sources: Kiri, https://github.com/libracoder/kiri, `main` at `e4f744e`, release v0.3.3 of 2026-12-14, first tag 0.1.14 of 2026-11-02, Apache-2.0. Lookalike repos exist (`hahahuy/kiri`, `arifnof/kiri`, `kiri-ngrok-alternative/kiri`). Do not use them.

- Kiri is a Rust daemon that serves the Docker Engine API. It replaces dockerd, containerd, the shim and `runc`. On Linux it uses no VM: it starts each container with `clone3` into namespaces and a cgroup. [doc] README "How Kiri Works", `docs/features.md` "Linux hosts"
- It is not rootless. The daemon refuses an euid other than 0 ("needs root"). The `kiri` group is root-equivalent. Support to run the engine in a user namespace (#597) is "unreleased". User-namespace remap is documented only for the CRI `hostUsers: false` path. [src] `crates/kiri/src/daemon/mod.rs`. [doc] `docs/features.md`, `docs/fix-registry.md`, `docs/kubernetes-node.md`
- Use: `docker --context kiri compose up`, or `DOCKER_HOST=unix:///run/kiri/docker.sock`. The devcontainer CLI can likely use it through `DOCKER_HOST`. Not tested. [doc] README. [inference]
- The speed numbers are the project's own (README "Benchmarks", Ubuntu 24.04). Published-port traffic is 10.3 Gbit/s against 100.7 Gbit/s for Docker (a user-space relay). No independent benchmark exists. Kernel 7.x is not tested. Release 0.2.2 fixed Arch overlayfs-index problems. [doc]
- Advisories: for example GHSA-pcqf-qg5g-c5j8 and GHSA-59gg-7j35-5826. [advisory]
- Fit: rootful, `runc`-class isolation, a young code base and many recent escape-class advisories. It does not meet the goal of this note. [inference]

## 4. Recommendation

Move to rootless Docker on `runc`. Keep the non-root container users. Do not try to copy `keep-id`: a subuid that owns no host file is the safer outcome. Keep gVisor and Kata out, for the reasons of ADR 0003 and the microVM note.

### Host prerequisites (Omarchy, Arch, kernel 7.x, cgroup v2)

1. Packages: `docker`, `rootlesskit` (Arch `extra`), `docker-rootless-extras` (AUR). `newuidmap` and `newgidmap` (Arch `shadow`). Optional: `passt` for the pasta driver.
2. `/etc/subuid` and `/etc/subgid` with at least 65,536 IDs for your user. The 2026-11-08 host check found 1,441,792 IDs. [note] [podman-sandbox-runtimes](podman-sandbox-runtimes.md)
3. `kernel.unprivileged_userns_clone=1` (measured: `1`). cgroup v2 (measured). systemd 252 or later for the `cpu` delegation. A user dbus session.
4. `sudo loginctl enable-linger $USER`.
5. Stop the rootful daemon: `sudo systemctl disable --now docker.service docker.socket`. Remove the user from the `docker` group.
6. `systemctl --user enable --now docker`. Check that `docker info` shows `rootless` and `Cgroup Driver: systemd`.
7. Keep the rootless `buildkitd` (ADR 0005). Keep k3s as it is.

### Repo changes

1. `init.sh`: compute `subuid_start` from `/etc/subuid`. Set the ACLs for `subuid_start + 10000` (proxy) and `subuid_start + 10001` (cleanup). Add a check that `docker info` shows `rootless`.
2. `compose.yaml`: change the header ("rootful Docker"). Change `kubernetes:host-gateway` to the result of spike S2.
3. `policy/agent.yaml`: replace the `172.16.0.0/12` comment and allow the new k3s address only (spike S2).
4. The BuildKit socket: an ACL or a group for `subuid_start + 999`, made again at each `buildkitd` start (spike S3).
5. `README.md` prerequisites, `docs/networking.md` (the `ufw` step), `docs/security-controls.md` (the `docker` group, the escape outcomes).
6. A new ADR that replaces the "rootless" option of ADR 0002 and the `docker` group consequence. ADR 0005 keeps its text.
7. A one-time move of `sandbox-home` and `sandbox-cache`.
8. No change to `devcontainer.json`. `updateRemoteUserUID: false` stays.

## 5. Update of 2026-12-20: the k3s path and the BuildKit folder

Sources read on 2026-12-20: moby `contrib/dockerd-rootless.sh` at `a59bf47`. RootlessKit `master`: `cmd/rootlesskit/main.go` and `docs/network.md`. BuildKit tag `v0.35.0`: `examples/systemd/user/buildkit.service` and `cmd/buildkitd/main.go`. containerd `main`: `pkg/sys/socket_unix.go`.

**k3s path (spike S2):**

- `dockerd-rootless.sh` picks `slirp4netns` when it is installed, else `pasta`. `DOCKERD_ROOTLESS_ROOTLESSKIT_DISABLE_HOST_LOOPBACK=false` removes `--disable-host-loopback`. The script adds `$DOCKERD_ROOTLESS_ROOTLESSKIT_FLAGS` to the `rootlesskit` command line. [src]
- The RootlessKit flag `--cidr` sets the network of `pasta`, `slirp4netns` and `gvisor-tap-vsock`. The default is `10.0.2.0/24`. [src] `main.go`
- With `slirp4netns` and the host loopback open, the host `127.0.0.1` is at the gateway address `.2`. With `gvisor-tap-vsock`, it is at `.1`. [doc] `network.md`
- So `--cidr=172.16.0.0/24` and `host-gateway-ip: 172.16.0.2` put the host loopback in `172.16.0.0/12`. `policy/agent.yaml` does not deny that range. `extra_hosts` and the deny list do not change. [inference]
- Docker's default address pools start at `172.17.0.0/16`, so `172.16.0.0/24` does not overlap a Compose network. [inference] Not read in the moby source.
- Each container on a network that is not internal can then reach each host loopback port. In this sandbox, only the proxy is on such a network. [inference]

**BuildKit folder (spike S3):**

- The upstream user unit is `Type=notify`. `buildkitd` makes its listeners first and sends `READY` after them. systemd starts `ExecStartPost` after `READY`, so the socket exists when `setfacl` runs. [src] `buildkit.service`, `main.go` (`newGRPCListeners`, `serveGRPC`)
- containerd `GetLocalListener` makes a missing socket folder with mode `0770` and sets the socket to `0660`. [src] `socket_unix.go` (`mkdirAs`, `GetLocalListener`)
- `compose.yaml` mounts the folder, not the socket. The agent (host uid `subuid_start + 999`) needs `x` on the folder and `rw` on the socket. An ACL on the socket alone gives `EACCES`. [inference]
- `buildkitd` makes the socket again at each start. An `ExecStartPost` drop-in sets both ACLs at each start. [inference]

## Open questions (spike on the host)

- **S1.** Does the Compose network work as it is: `internal: true`, `inhibit_ipv4`, the `/29` subnet, the fixed IPs? Check: the agent reaches only `10.200.0.2:18080`. `curl` to an outside IP fails.
- **S2.** Which path reaches the host k3s API? Options: `host-gateway-ip` in the daemon config with the host loopback open (`10.0.2.2` or `10.0.2.1`), or the host LAN address. Each needs a proxy policy exception. Check: `kubectl get ns` through the proxy works, and the proxy refuses another host loopback port.
- **S3.** What are the owner and mode of `$XDG_RUNTIME_DIR/buildkit/buildkitd.sock`? Does `docker build` from your shell in the sandbox connect? Does an ACL survive a `buildkitd` restart?
- **S4.** Does nono start in the rootless container, and does the live socket test still give `EACCES`?
- **S5.** Is the limit set enforced: `cpus: 8`, `mem_limit: 6g`, `memswap_limit`, `pids_limit: 2048`? Check `cat /sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers` and a 7 GB allocation.
- **S6.** Which storage driver does the rootless daemon pick on btrfs, and is it native? `docker info` must not show `vfs` or `fuse-overlayfs`.
- **S7.** Speed: `herdr --version`, `bash -lic true` and a `git status` on the clone, against the ADR 0003 numbers. A large download through the proxy with `gvisor-tap-vsock` and with `pasta`.
- **S8.** Do VS Code "Reopen in Container" and Zed open the sandbox with the `rootless` context?

## Not checked

- No part of this note ran on rootless Docker. Every "Yes" in section 1 is from the docs or an inference until the spike.
- Docker's own seccomp profile text for rootless mode. The note relies on `docker info` showing `builtin`.
- Throughput of `pasta` with Docker on this host. The upstream table is a loopback iperf3 test.
