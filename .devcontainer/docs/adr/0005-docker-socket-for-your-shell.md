---
status: accepted
---

# The host Docker socket for your shell, not for the agents

You want to run `docker` and `docker buildx build` in the sandbox. ADR 0003 removed the builder. This decision mounts the Docker socket of the host into the agent container. Only the processes outside nono can use it. It replaces the builder part of [ADR 0003](0003-nono-on-runc.md). You plan to move the host to rootless Docker.

## Decision

- `compose.yaml` bind-mounts the host socket at `/run/docker/docker.sock` and sets `DOCKER_HOST` to it. `init.sh` writes the host path (`DOCKER_SOCKET`) and the group of the socket (`DOCKER_GID`) into `.devcontainer/.env`. It reads the path from `docker context inspect`, so rootful and rootless Docker both work. `group_add` gives the agent user that group.
- The agent image has the Docker CLI and buildx, with no daemon. buildx uses its default `docker` driver.
- `DOCKER_CONFIG` is `~/.config/docker` in the home volume. It holds only the ghcr.io placeholder and the buildx state. VS Code keeps `~/.docker` for its credential helper.
- The agents cannot use the socket. Two layers block it:
  1. **Landlock, in the kernel.** `configs/landlock-unix-sockets` runs inside nono, before `claude` and `qwen`. It adds a Landlock layer that handles `LANDLOCK_ACCESS_FS_RESOLVE_UNIX` with no allow rule. The kernel then refuses with `EACCES` each connect to a pathname socket that exists before the agent starts. Sockets that the agent makes itself stay usable. The wrapper stops the agent start if the kernel has Landlock ABI 8 or older.
  2. **nono.** `filesystem.deny` lists `/run/docker`, `~/.docker` and `~/.config/docker`. `af_unix_mediation` refuses the connect, because the profile grants no Unix socket there.
- `docker push` from the sandbox is not supported. Build with `docker`, then `docker save -o <file> <ref>` (or `--output type=docker,dest=<file>`), then `crane push <file> <ref>`. `crane` goes through the proxy, which swaps the placeholder for the real token. No new secret enters the container.

## Why

- **You asked for the socket.** On rootless Docker, the socket gives the power of your host user, not root.
- **nono alone is not a kernel wall for sockets.** nono 0.83 enforces Landlock only up to ABI 6 (`MAX_ENFORCED_ABI`). Its socket check is a seccomp user notifier that continues the call. The kernel header says that such a notifier "_cannot_ be used to implement a security policy". Landlock ABI 9 (Linux 7.1) can block the connect in the kernel. The host runs Linux 7.3.
- **No real token in the container.** The daemon keeps no login. The CLI sends the login with each push in the header `X-Registry-Auth` ([Engine API, Authentication](https://docs.docker.com/reference/api/engine/version/v1.57/#section/Authentication)). The daemon then talks to ghcr.io directly, not through the proxy. A placeholder in that header fails. A real token would have to be in the container.

## Considered options

- **Rootless BuildKit in its own container.** Narrower than the socket, but it needs `seccomp=unconfined`, and `--load` does not work. You rejected it.
- **A credential helper that reads a separate `write:packages` token from the tmpfs secrets folder.** `init.sh` would write the token. Rejected: a real token in the agent container.
- **`docker login`, which stores the token in `DOCKER_CONFIG` on disk.** Rejected: a real token on disk in the home volume.
- **nono alone.** Rejected: its socket check is not enforced by the kernel.

## Consequences

- **Full Docker API for each process outside nono.** Your terminals, the VS Code server, each VS Code extension and the git hooks can use the socket. On rootful Docker, this is root on the host. On rootless Docker, this is your host user. A bad extension or a bad package in your shell can mount your home, read the token files in `$XDG_RUNTIME_DIR/sandbox-secrets`, or start a container on any network.
- **A second way out.** The proxy does not see the socket. RUN steps and `docker pull` go from the host daemon to the Internet, with no allowlist and no audit log. `docker push` sends the placeholder directly to ghcr.io, and the push fails.
- **The agents lose outer sockets.** The Landlock layer also blocks the sockets of other agent sessions in `/tmp/agent/cc-socks` and the socket of the nono URL opener. Messages between two Claude sessions and opening a URL from the agent can fail.
- A kernel with Landlock ABI 8 or older (before Linux 7.1) stops the agent start. Use a newer kernel. Do not remove the wrapper.
- `init.sh` writes `.devcontainer/.env` at each start. Git ignores it.
- Trap: the mount is one file, so it keeps the old socket after the daemon makes a new one. After a restart of the Docker daemon, restart the sandbox. A folder mount would expose all of `/run` or `$XDG_RUNTIME_DIR`, with the token files.
- `crane push` of a file loads one image from `manifest.json`. A multi-platform image may fail or lose platforms. Check it on the host before you rely on it.

## Open

- A `docker push` wrapper through crane: parked.

## Rootless Docker (unverified)

In rootless mode, "container UID 0 is mapped to the host UID of the user running rootless Docker (the result of `id -u`); container UID n (for n >= 1) is mapped to subuid + (n - 1)" ([UID/GID mapping](https://docs.docker.com/engine/security/rootless/uid-gid-mapping/)).

- **The socket.** The agent user (uid 1000) is host uid `subuid + 999`, not your user, so its connect gets `EACCES`. `group_add` does not help. Fix to test: `init.sh` runs `setfacl -m u:$((subuid + 999)):rw "$sock"`. The daemon makes the socket again at each start, so `init.sh` must set the ACL each time.
- **Other parts to check:** the uid ACLs of `init.sh` (10001, 10002), the owner of the volumes and of the `../.git` mount, `inhibit_ipv4` and `internal: true`, the fixed IPs, `host-gateway` for k3s, and the cgroup limits. A separate research covers the move.

Research: [nono-docker-socket-block](../../../docs/research/nono-docker-socket-block.md).
