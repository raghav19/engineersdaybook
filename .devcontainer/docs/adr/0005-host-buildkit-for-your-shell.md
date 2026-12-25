---
status: accepted
---

> On 2026-12-25 we put this decision on hold. [ADR 0008](0008-rootless-podman-quadlet-proxy.md) moves the sandbox to rootless Podman with no BuildKit for now. CI builds the images. BuildKit for your shell is later work in #826.

# Host BuildKit for your shell, via the buildx remote driver

You want to run `docker buildx build` in the sandbox. ADR 0003 removed the builder. This decision mounts the Unix socket of a rootless `buildkitd` that runs on the host, and builds with the buildx remote driver. Only the processes outside nono can use it. It replaces the builder part of [ADR 0003](0003-nono-on-runc.md).

## Decision

- The host runs a standalone rootless `buildkitd`. Its socket must be at `$XDG_RUNTIME_DIR/buildkit/buildkitd.sock`, the default path. This is a host prerequisite that you set up: [README.md#build-images-in-the-sandbox](../../README.md#build-images-in-the-sandbox). The sandbox does not start it.
- `compose.yaml` bind-mounts the folder of that socket read-only at `/run/buildkit`. `init.sh` writes `BUILDKIT_HOST_DIR` into `.devcontainer/.env`, because Compose cannot expand `$XDG_RUNTIME_DIR` in a variable.
- The mount is the folder, not the socket file. A file mount keeps the old socket after `buildkitd` makes a new one, so each restart of `buildkitd` needed a restart of the sandbox. With the folder mount, the sandbox sees the new socket.
- `init.sh` stops the start if the running `buildkitd` (`buildctl debug info`) is not the installed version (`buildkitd --version`). This catches an upgrade without a restart.
- The agent image has the Docker CLI and buildx from mise (`agent/tools/infra.toml`), with no `dockerd` and no daemon. `agent/Dockerfile` links buildx into the docker cli-plugins folder, so `docker build` (a wrapper around buildx) finds it. `lifecycle/on-create.sh` creates the builder `sandbox` with the remote driver. `BUILDKIT_HOST` gives the socket. `BUILDX_BUILDER` selects the builder. Both are env in `compose.yaml`.
- `DOCKER_CONFIG` is `~/.config/docker` in the home volume. It holds only the ghcr.io placeholder for `crane` and the buildx state. It survives a restart. VS Code keeps `~/.docker` for its credential helper.
- The agents cannot use the socket. nono blocks it with its settings only, and no custom code:
  - `linux.af_unix_mediation: "pathname"` makes nono check each connect to a pathname socket. The profile grants no Unix socket in `/run/buildkit`, so the connect gets `EACCES`.
  - `filesystem.deny` lists `/run/buildkit`, `~/.docker` and `~/.config/docker`.
- The push path uses `crane`, not the builder. Build to a file, then push:
  `docker build --output type=docker,dest=~/.cache/img.tar .`, then `crane push ~/.cache/img.tar <ref>`. `crane` goes through the proxy, which swaps the placeholder for the real token. No new secret enters the container.

## Why

- **Build only, not the full Docker API.** The buildkit socket runs builds. It does not give the Docker API, so no process in the container can start a container, mount your home, or get host root through the socket. The host Docker socket (rejected) gave all of that.
- **No extra container to manage.** A `buildkitd` service in Compose would add a container, a storage volume and a third proxy. The host already runs `buildkitd`.
- **No real token in the container.** The remote driver `--push` and `push=true` send the build straight from `buildkitd` to the registry, past the proxy, so the ghcr.io placeholder fails. `crane` is the push path: the proxy swaps the placeholder for the real token. A real token never enters the container.

## Considered options

- **The host Docker socket.** Full Docker API for each process outside nono: root on a rootful host. You rejected it as too much power.
- **A rootless BuildKit container in Compose.** It needs `seccomp=unconfined`, a storage volume and its own proxy. You rejected the extra container.
- **A Landlock wrapper inside nono** (`LANDLOCK_ACCESS_FS_RESOLVE_UNIX`, ABI 9, Linux 7.1). It blocked the socket in the kernel in a live test. Rejected: you do not want custom code in front of nono. The fix comes from nono instead.

## Consequences

- **Build is a way out that the proxy does not see.** `RUN` steps and the base-image pull go from the host `buildkitd` to the Internet, with no allowlist and no audit log. Keep this in mind for an untrusted Dockerfile.
- **Blast radius.** Any process outside nono (your terminals, the VS Code server and its extensions, the git hooks) can reach the socket and run a build. A `RUN` step runs in the host `buildkitd` worker: your host user with a rootless `buildkitd`, host root with a rootful one. Run a rootless `buildkitd`.
- **nono blocks normal and accidental use, but the block is not a kernel wall.** The nono socket check is a seccomp user-notification check. The kernel header `seccomp.h` says that such a check "_cannot_ be used to implement a security policy": the supervisor reads the address, then the call continues, and a multithreaded program can change the address in between. A live race in this sandbox won about 25% of the time (see the research note). A deliberate program can reach the socket; normal and accidental use is blocked. The fix is kernel-enforced `LANDLOCK_ACCESS_FS_RESOLVE_UNIX` in nono: [nono #2080](https://github.com/nolabs-ai/nono/issues/2080) and [nono PR #2391](https://github.com/nolabs-ai/nono/pull/2391), both open. Adopt it on a nono upgrade, then run the live connect test again. For a high-risk build, nono's own advice is an outer VM.
- `init.sh` writes `.devcontainer/.env` at each start. Git ignores it.
- Your shell also sees the other sockets in the folder, for example the OTel socket of `buildkitd`. nono denies all of `/run/buildkit` to the agents.
- After an upgrade of `buildkitd`, restart its service. The sandbox needs no restart.
- The remote driver `--load` does not work: there is no Docker daemon in the container to load the image into. Use `--output type=docker,dest=<file>` and `crane`.
- `crane push` of a file loads one image from `manifest.json`. A multi-platform image may fail or lose platforms. Check it on the host before you rely on it.

## The uid of the socket

- On your current rootful Docker, container uid 1000 (agent) is host uid 1000, your user. A rootless `buildkitd` socket is owned by your user, so the agent user reaches it directly.
- On a rootless Docker host, container uid 1000 is host uid `subuid_start + 999`, not your user, so the connect gets `EACCES`. The fix is the same as for the old docker socket: a drop-in for the `buildkitd` user unit with `ExecStartPost=/usr/bin/setfacl -m u:<subuid_start+999>:rw <socket>`. The daemon makes the socket again at each start. [ADR 0006](0006-rootless-docker.md) replaces this section. Source: [rootless-docker-for-the-sandbox](../../../docs/research/rootless-docker-for-the-sandbox.md). Document only; not set up here.

Research: [nono-docker-socket-block](../../../docs/research/nono-docker-socket-block.md).
