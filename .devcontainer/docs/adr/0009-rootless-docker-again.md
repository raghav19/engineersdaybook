---
status: accepted
---

# Rootless Docker, not rootless Podman

The sandbox moves to rootless Docker. [ADR 0006](0006-rootless-docker.md) is valid again, with the changes below. This decision replaces [ADR 0008](0008-rootless-podman-quadlet-proxy.md), which chose rootless Podman. No sandbox ran on ADR 0008.

## Decision

- **One daemon.** One rootless Docker daemon runs the sandbox and the k3d clusters. The commands `docker`, `devcontainer` and `k3d` stay the same.
- **Compose starts the sandbox.** `compose.yaml` and `init.sh` stay. The devcontainer CLI or VS Code starts them.
- **Rootful Docker stays during the move.** The Docker context selects the daemon. We remove rootful Docker after the new sandbox works for some days.
- **The subuid range must start at 100000.** The size can be 65536 or more. The agent is then host uid 100999, and the proxy is 110000.
- **The cgroup drop-in is optional.** The systemd user manager on this host already gives `cpu`, `cpuset`, `io`, `memory` and `pids`.
- **BuildKit waits.** The move does not test it. CI builds the images.

## Why

- **The Docker experience.** Most developers know Docker, and VS Code officially supports it. VS Code does not officially support Podman.
- **The same isolation as Podman.** Both map the agent to host uid 100999, which owns no host file. No root daemon runs.
- **k3d works.** On 2026-12-25, k3d v5.9.0 made a cluster on rootless Docker 29.10.1 in 7 s, with no extra setting. The k3d docs do not mention rootless Docker, so this test is the evidence.
- **No open start bug.** `devcontainer up` can hang on Podman ([devcontainers/cli#1236](https://github.com/devcontainers/cli/issues/1236)).
- **Less work.** The host files and the guide of ADR 0006 are merged.

## Considered options

- **Rootless Podman for the sandbox and rootful Docker for k3d** (ADR 0008). It works in tests, but it needs two engines. Quadlet gives systemd control of the proxy. That is its largest advantage.
- **Rootful Docker, as before.** It needs no work. The root daemon and the `docker` group stay, and both give root on the host.
- **k3d on rootless Podman.** The k3d docs call it experimental, and many issues are open.

## Consequences

- systemd does not control the proxy container. A systemd service for the proxy and its secrets is later work in #826.
- An escape from a k3d node lands as your user, not as root. k3d nodes are privileged containers.
- Your user can read the real tokens and use the Docker socket. This is the same as in ADR 0006.
- The k3d clusters of the rootful daemon do not move. Create them again.
- CoreDNS, Ingress and a k3d cluster with more than one node are not tested on rootless Docker.

Research: [k3d-rootless-engines](../../../docs/research/k3d-rootless-engines.md), [rootless-docker-for-the-sandbox](../../../docs/research/rootless-docker-for-the-sandbox.md). Tracking issue: #826.
