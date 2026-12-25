# Rootless Docker for the agent sandbox

Question: Can the agent sandbox in `.devcontainer/` (the devcontainer CLI, VS Code Dev Containers, and `compose.yaml` with `proxy`, `secrets-cleanup` and `agent`) run on rootless Docker on the host? What must change?

Source: read on 2026-12-09. Docker docs at `docker/docs` commit `bb7c528`: `content/manuals/engine/security/rootless/{_index,uid-gid-mapping,tips,troubleshoot}.md`. Moby tag `docker-v29.10.1`: `contrib/dockerd-rootless.sh`, `daemon/daemon_unix.go`, `daemon/listeners/listeners_linux.go`. `docker/go-connections` `v0.8.2` `sockets/unix_socket_unix.go`. RootlessKit `v3.4.0` `docs/network.md`. `microsoft/vscode-docs` commit `01c686d`: `remote/advancedcontainers/develop-remote-host.md`. `devcontainers/cli` commit `38106be`: `src/test/cli.docker-arg.test.ts`. Linux `v7.3` `Documentation/userspace-api/landlock.rst`. Moby issues [#47684](https://github.com/moby/moby/issues/47684) and [#54205](https://github.com/moby/moby/issues/54205). Kernel values read in the agent container on this host (kernel `7.3.6-15-omarchy`).
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): nono needs no root and no user namespace. This note adds that Landlock also works in a rootless container, and that kernel 7.3 has Landlock ABI 11 with `LANDLOCK_ACCESS_FS_RESOLVE_UNIX`.
Related: [podman-sandbox-runtimes](podman-sandbox-runtimes.md): rootless Podman did not enforce `pids_limit`, `mem_limit` and `cpus` under gVisor. Rootless Docker enforces them with cgroup v2, systemd and delegation.
Related: [agent-sandbox-build-capability](agent-sandbox-build-capability.md): a host Docker socket gives the power of the daemon user. Under rootless Docker, that is the host user, not root.
Related: [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): the newer note (2026-12-19). It agrees with the uid ACLs, the limits and the `host-gateway` change. It adds the runtime comparison, the RootlessKit `--cidr` path to the host loopback and the BuildKit socket ACL. The host Docker socket of TASK B is not in the current design.
Related: [k3d-rootless-engines](k3d-rootless-engines.md): the k3d docs do not mention rootless Docker.

## Answer

- **Yes, with changes.** No part of the design is blocked. Four items change: the uid ACLs in `init.sh`, `cpus` (needs the `cpu` controller delegated), `host-gateway` for k3s, and the socket permission for TASK B. [docs] [src] [inference]
- **Rootless removes host root.** The daemon, containerd, runc and the containers run in a user namespace of your user. Container uid 0 is your host uid. Container uid `n` is `subuid_start + n - 1`. [docs]
- **Rootless does not reduce what the Docker socket gives.** A holder of the socket can start a container that mounts your `$HOME` and `$XDG_RUNTIME_DIR`. That includes the real tokens in `sandbox-secrets`. [inference]
- **nono is not affected.** Landlock is unprivileged and works in any user namespace. The kernel decides the Landlock ABI, not Docker. [docs] [measured]

## Item check

| # | Item of the sandbox | Verdict | Source |
|---|---|---|---|
| 1 | devcontainer CLI, VS Code Dev Containers, Compose v2 | Works. The setup tool makes and selects the CLI context `rootless`. Without the Container Tools extension, Dev Containers "will use the current context". The devcontainer CLI runs the `docker` CLI with the env, so `DOCKER_HOST` also works. Keep `updateRemoteUserUID: false`. | [docs] rootless `_index.md` lines 82-91, vscode-docs `develop-remote-host.md` lines 137-139, cli test lines 13-19 |
| 2 | `user: 10001` and `10002`, and `setfacl -m u:10001` in `init.sh` | Change. Container uid 10001 is host uid `subuid_start + 10000`. The ACL must name that host uid. `secrets-cleanup` is `subuid_start + 10001`. | [docs] `uid-gid-mapping.md` lines 14-16 |
| 3 | Bind mounts (`../.git`, `./policy`, `./configs`, `ca.crt`, `sandbox-k3s-ca`) | Works if the files are readable by "other". Your files show as owned by `root` in the container. The `agent` (uid 1000) is a subuid, not your host uid, so it reads them only through the "other" bits. Today, container uid 1000 is probably your own host uid. | [docs] `uid-gid-mapping.md` lines 20-22, [inference] |
| 3b | Named volumes `sandbox-home`, `sandbox-cache` | Change. The rootless daemon has its own data root `~/.local/share/docker`. The old volumes and images are not visible. Copy the volumes with `tar`. | [docs] `tips.md` line 52 |
| 4a | `internal: true`, `inhibit_ipv4`, fixed IPs in the /29 | Expected to work: the bridge driver and its rules run in the network namespace of RootlessKit. Not stated in the docs. Test it. | [inference] |
| 4b | Egress of the proxy on `default` | Works through a user-mode TCP/IP stack (slirp4netns, or gvisor-tap-vsock when slirp4netns is not installed). "Net throughput: Slow". | [docs] `troubleshoot.md` lines 239-246 |
| 4c | `extra_hosts: kubernetes:host-gateway` (k3s API) | Breaks as is. `host-gateway` is the gateway of the default bridge, which is in the RootlessKit namespace, not the host. Set `host-gateway-ip` in `~/.config/docker/daemon.json`. | [src] `daemon_unix.go` lines 914-930, moby #47684 |
| 4d | Host loopback | `dockerd-rootless.sh` passes `--disable-host-loopback` by default. Containers cannot reach `127.0.0.1` of the host. 10.0.2.2 (slirp4netns) or 10.0.2.1 (gvisor-tap-vsock) reaches the host loopback only after you set `DOCKERD_ROOTLESS_ROOTLESSKIT_DISABLE_HOST_LOOPBACK=false`. | [src] `dockerd-rootless.sh` lines 23-24, 170-173; [docs] RootlessKit `network.md` lines 79-88, 226-233 |
| 5 | `mem_limit`, `memswap_limit`, `pids_limit`, `cpus` | Change. Limits need cgroup v2 and systemd. By default only `memory` and `pids` are delegated. With `cpus` and no `cpu` controller, the daemon refuses the container: "NanoCPUs can not be set". Add `Delegate=cpu cpuset io memory pids`. This host has cgroup v2. | [docs] `tips.md` lines 139-171; [src] `daemon_unix.go` lines 471-472; [measured] `/sys/fs/cgroup` is `cgroup2fs` |
| 6 | `read_only`, `cap_drop: ALL`, `no-new-privileges`, `init`, `tmpfs`, `ulimits: core 0` | Works. The builtin seccomp profile still applies. AppArmor is not supported in rootless mode. The compose file sets no AppArmor option. | [docs] `_index.md` lines 140-146, `troubleshoot.md` lines 73-74 |
| 7 | nono (Landlock + seccomp) in the agent | Works. Landlock lets "any process, including unprivileged ones" restrict itself. It needs `no_new_privs`, which nono sets. This kernel reports Landlock ABI 11. ABI 9 adds `LANDLOCK_ACCESS_FS_RESOLVE_UNIX`, which limits `connect()` to pathname Unix sockets. | [docs] `landlock.rst` lines 19, 280-281, 793-795; [measured] `landlock_create_ruleset(NULL, 0, VERSION)` = 11 |
| 8 | Host Docker socket for TASK B | Change. The socket is mode 0660, owner uid 0 and group of the daemon (your uid and gid on the host). In the container, it shows as `root`. The `agent` (a subuid) gets `EACCES`. Fix: a host ACL for host uid `subuid_start + 999`. | [src] `listeners_linux.go` lines 35-45, go-connections `unix_socket_unix.go` lines 69-70; [inference] |
| 9 | Security gain | See below. | |

## Host values read on 2026-12-09

- `kernel.unprivileged_userns_clone` = 1. `user.max_user_namespaces` = 54413. The rootless prerequisites for user namespaces are met. [measured]
- cgroup v2 (`cgroup2fs`). [measured]
- Landlock ABI 11 on kernel 7.3.6. [measured]
- Not read (needs the host): `/etc/subuid` and `/etc/subgid` for your user, the delegated controllers of `user@$(id -u).service`, whether `slirp4netns` is installed, and whether k3s listens on a non-loopback IP.

## Changes for the sandbox, by effort

1. **`init.sh` ACLs (small).** Read `subuid_start` from `/etc/subuid` for your user. Set `proxy_uid=$((subuid_start + 10000))` and `cleanup_uid=$((subuid_start + 10001))`. Keep the uids in `compose.yaml`. Alternative: run the proxy as container uid 0. Then it is your host uid, and it needs no ACL. Rejected: an escape from the proxy then gets your user. [inference]
2. **cgroup delegation (small, host).** Add `/etc/systemd/system/user@.service.d/delegate.conf` with `Delegate=cpu cpuset io memory pids`. Without it, the `agent` does not start because of `cpus: 8`. [docs] [src]
3. **k3s API (small, host).** Option A: k3s listens on a stable host IP (the k3s default bind address is all interfaces; check). Set `"host-gateway-ip": "<that IP>"` in `~/.config/docker/daemon.json`. The connection leaves through the user-mode stack like any host program. Keep the loopback protection. Option B: `DOCKERD_ROOTLESS_ROOTLESSKIT_DISABLE_HOST_LOOPBACK=false` and `"host-gateway-ip": "10.0.2.2"` (slirp4netns). Rejected: every container on a non-internal network can then reach every loopback service of the host. The TLS name `kubernetes` stays valid with both options. [src] [inference]
4. **Socket for TASK B (small, host).** Add a drop-in for the user unit `docker.service` with `ExecStartPost=/usr/bin/setfacl -m u:<subuid_start+999>:rw %t/docker.sock`. The daemon makes the socket again at each start, so `init.sh` alone is not enough. Rejected options: `group_add: ["0"]` gives the agent your primary group in the container. `user: 0` for the agent makes the agent your host user. A `socat` relay adds a root process. [inference]
5. **Volume copy (one time, medium).** Before you stop the rootful daemon: `docker run --rm -v sandbox-home:/v debian tar -C /v -cpf - . > sandbox-home.tar`. Same for `sandbox-cache`. After the switch: `docker volume create sandbox-home`, then `docker run --rm -i -v sandbox-home:/v debian tar -C /v -xpf - < sandbox-home.tar`. tar keeps the numeric uid 1000, which then maps to the subuid of `agent`. [inference]
6. **Watch item.** Linux v7.4-rc1 disables `br_netfilter` in user namespaces. Docker uses it only for `icc=false` and `--userland-proxy=false`. This sandbox uses neither. [docs] moby #54205

## Security trade-off

- **Gain:** the daemon, containerd and runc no longer run as root. A container escape or a daemon bug gets at most your user, and from the `agent` (uid 1000) only an unused subuid. Today a container escape gets root. [docs] [inference]
- **No gain for the socket:** the socket still gives your full user power. A process with the socket can mount `$HOME` (SSH keys, `~/.bashrc`, `~/.config/systemd/user`) and `$XDG_RUNTIME_DIR/sandbox-secrets` (the real tokens in plain text). So each process outside nono in the agent container (VS Code server, extensions, your terminals, git hooks) can read the real tokens and pass the proxy. [inference]
- **Cost:** egress through the user-mode stack is slower. AppArmor is not available. Rootless needs unprivileged user namespaces, which this host already allows. [docs] [measured]

## Host steps (run on the host, not in the sandbox)

1. `grep "^$(id -un):" /etc/subuid /etc/subgid`: each needs at least 65,536 IDs. [docs]
2. Copy the volumes (change 5).
3. `sudo systemctl disable --now docker.service docker.socket`. [docs]
4. Install the rootless extras (`dockerd-rootless-setuptool.sh`). On Arch, check that your `docker` package has the script. Otherwise use the documented script `https://get.docker.com/rootless`. Then `dockerd-rootless-setuptool.sh install`, `systemctl --user enable docker` and `sudo loginctl enable-linger $(id -un)`. Linger keeps the daemon and `/run/user/<uid>` alive with no login session. [docs]
5. Delegation (change 2), then `sudo systemctl daemon-reload`.
6. `~/.config/docker/daemon.json` with `host-gateway-ip` (change 3), and the socket ACL drop-in (change 4). Then `systemctl --user daemon-reload && systemctl --user restart docker`.
7. `docker info` must show `Context: rootless`, `rootless` under Security Options, and `Cgroup Driver: systemd`. [docs]

## Not verified

| Point | Test that proves it |
|---|---|
| `internal: true` still gives the agent no route out | In the agent: `curl -m5 --noproxy '*' https://example.com` fails, and `ip route` has no default route. |
| `inhibit_ipv4` still blocks the bridge gateway | In the agent: no IPv4 address answers on the gateway of `sandbox`. |
| `cpus`, `mem_limit`, `pids_limit` are enforced | In the agent: `cat /sys/fs/cgroup/cpu.max /sys/fs/cgroup/memory.max /sys/fs/cgroup/pids.max`. |
| The proxy reaches k3s with option A | `kubectl get ns` in the sandbox. |
| The socket ACL survives a daemon restart | `systemctl --user restart docker`, then `getfacl $XDG_RUNTIME_DIR/docker.sock`. |
| The repo files are readable by "other" | On the host: `find .git .devcontainer/policy .devcontainer/configs ! -perm -o=r` prints nothing. |
| VS Code over Remote-SSH picks the `rootless` context | Open the folder in a container. The Dev Containers log shows `/run/user/<uid>/docker.sock`. |
