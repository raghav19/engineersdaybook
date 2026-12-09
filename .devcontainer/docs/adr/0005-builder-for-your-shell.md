---
status: accepted
---

# A BuildKit builder for your shell, not for the agents

You want to run `docker buildx build` in the sandbox. ADR 0003 removed the builder. This decision adds a builder again, but only for the processes outside nono: your shell, VS Code and Herdr. It replaces the builder part of [ADR 0003](0003-nono-on-runc.md).

## Decision

- The service `builder` in `compose.yaml` runs rootless BuildKit (`moby/buildkit:<version>-rootless`) on `runc`.
- The builder shares only its Unix socket with the agent container: the volume `buildkit-sock`, read-only at `/run/buildkit`. The agent container gets no Docker socket.
- The agent image has the Docker CLI and buildx, with no daemon. `lifecycle/on-create.sh` defines the builder `sandbox` with the `remote` driver. `BUILDX_BUILDER` selects it.
- `DOCKER_CONFIG` is `~/.config/docker` in the home volume. It keeps the ghcr.io placeholder and the buildx state after a restart. VS Code keeps `~/.docker` for its credential helper.
- The nono profile denies the agents `/run/buildkit`, `~/.docker` and `~/.config/docker`. nono also refuses the socket connect, because the profile grants no Unix socket there.
- The builder is on its own network `build`, a plain bridge. It reaches the Internet directly. It cannot reach the proxy.

## Why

- **Narrowest access.** The Docker socket gives root on the host. The BuildKit socket gives only RUN steps as uid 1000 in a user namespace.
- **Not for the agents.** ADR 0003 rejected a builder on `runc` because a build step of the agent could make any system call. nono now keeps the agents away from the socket. A build runs a Dockerfile that you start.

## Considered options

- **The host Docker socket, with the `docker` or `docker-container` driver.** This is root on the host for each process outside nono. The `docker-container` driver also starts a privileged BuildKit container.
- **The builder behind the proxy.** The registry calls and the RUN steps would need the proxy CA in each build. A RUN step that uses its own CA store would fail.
- **The builder on gVisor.** ADR 0003 removed gVisor from the host.
- **No builder.** CI builds the images. This stays the path for the agent image.

## Consequences

- Each process outside nono can use the socket: your shell, VS Code, each VS Code extension and the git hooks. A bad extension or a bad package in your shell can run a build.
- **A second way out.** The proxy does not see the Unix socket or the traffic of the builder. A RUN step reaches any host on the Internet, with no allowlist and no audit log. It gets no real token, because the builder holds none.
- The builder runs with `seccomp=unconfined` and `apparmor=unconfined`. A RUN step can make any system call to the host kernel. A kernel bug can give it uid 1000 of the host, which is often your user.
- `--load` does not work, because the sandbox has no Docker daemon. Use `--output type=docker,dest=<file>` and then `crane push <file> <ref>`. `crane` goes through the proxy, which swaps the ghcr.io placeholder for the real token. A `--push` from the builder sends the placeholder directly to ghcr.io and fails.
- The volume `buildkit-state` keeps the build cache. `docker volume rm sandbox_buildkit-state` clears it, after a `down`.
- `docker buildx ls` shows an error for the `default` builder, because no daemon exists. The builder `sandbox` works.

Research: [nono-deny-and-buildx-builder](../../../docs/research/nono-deny-and-buildx-builder.md), [remote-buildkit-for-agent-sandbox](../../../docs/research/remote-buildkit-for-agent-sandbox.md).
