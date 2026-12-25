---
status: superseded by ADR-0009
---

# Rootless Podman, with the proxy as a Quadlet unit

The sandbox moves from rootful Docker and Compose to rootless Podman on `crun`. systemd runs iron-proxy as a Quadlet container. The devcontainer CLI or VS Code creates the agent container from `devcontainer.json`, so Reopen and Rebuild stay. This decision replaces [ADR 0002](0002-compose-over-quadlet.md) and [ADR 0006](0006-rootless-docker.md). It puts [ADR 0005](0005-host-buildkit-for-your-shell.md) on hold.

The tests passed with the devcontainer CLI and fake secrets. VS Code, Zed, the real secrets and a real k3s call are not tested. The switch waits for a trial of the owner in VS Code with the real secrets.

## Decision

- **Proxy.** One Quadlet service, `sandbox-proxy`. Before the proxy starts, the `ExecStartPre=` scripts of the unit get the secrets and write them into a `RuntimeDirectory=` in RAM. systemd deletes the folder when the proxy stops. A restart keeps the folder and the CA, so a running agent continues.
- **GitHub token.** A systemd timer renews it each 30 minutes while the proxy runs.
- **Agent.** `devcontainer.json` holds all its settings, and `compose.yaml` goes away. `initializeCommand` starts the proxy and waits until it is healthy. If the proxy cannot get the secrets, no agent starts.
- **Host uids.** `--userns=host` in `runArgs` replaces the `keep-id` that the CLI adds. The agent is host uid 100999 and the proxy is 110000. The subuid range must start at 100000.
- **Network.** Internal, with no DNS and with fixed IPs. The proxy is the only way out.
- **The path to k3s.** In rootless Podman, the host is at `169.254.1.2`. `policy/agent.yaml` denies `169.254.128.0/17` in place of `169.254.0.0/16`. The proxy then reaches the host, and the metadata addresses, for example `169.254.169.254`, stay denied. It reaches a host service on `0.0.0.0`, not one on `127.0.0.1`. The policy also denies `172.16.0.0/12` again.
- **Admin access to k3s.** The decision of ADR 0006 stays, but it is later work in #826. The real token becomes the token of the ServiceAccount `sandbox-admin` with `cluster-admin`, and the proxy allows all verbs for `kubernetes`. An escape through a privileged pod is then root on the host. #802 asks the owner if an account that cannot create pods is better. Until then, the sandbox only reads the cluster, with `sandbox-reader`.
- **What stays.** nono runs each AI agent in the agent container ([ADR 0003](0003-nono-on-runc.md)), now on `crun`. The proxy keeps its own container ([ADR 0004](0004-keep-two-containers.md)).
- **Images.** The sandbox has no BuildKit for now. CI builds the images.

## Why

- **No root daemon.** An escape as the agent lands on a subuid that owns no host file. The sandbox does not need the `docker` group, which is root on the host.
- **systemd owns the secrets.** The unit replaces `init.sh` and the container `secrets-cleanup`. The folder goes away with the service.
- **The devcontainer tools own the agent.** You open, close and rebuild it as before.

ADR 0006 rejected rootless Podman for four reasons:

- **`keep-id`:** an escape lands as your user. `--userns=host` replaces it.
- **`tmpcopyup`:** each tmpfs has `notmpcopyup`.
- **No `inhibit_ipv4`:** an internal network with no DNS and no gateway gives a bridge with no address.
- **No official VS Code support:** this is still true. The owner accepts the risk.

## Considered options

The owner decided these on 2026-12-25.

- **The agent as a Quadlet unit too.** Rejected: the devcontainer tools must create and own the agent.
- **A separate service for the secrets.** Rejected: one service is simpler.
- **Rootless Docker** ([ADR 0006](0006-rootless-docker.md)). It keeps Compose, but systemd does not control the proxy container.
- **`LoadCredentialEncrypted=` in the unit.** Rejected: a stop during the decrypt blocks each later start. The script calls `systemd-creds` instead.
- **A timeout that stops the idle proxy.** Declined: the tokens stay until you stop the proxy.
- **The seccomp profile of Docker.** Declined: the default profile of Podman stays.

## Consequences

- The real tokens stay in RAM until `systemctl --user stop sandbox-proxy`. A stop of the devcontainer does not stop the proxy.
- After a full stop, the next start makes a new CA. It stops a running agent, because that agent trusts only the old CA.
- `devcontainer up` can hang when it creates the agent, for example at the first start ([devcontainers/cli#1236](https://github.com/devcontainers/cli/issues/1236), open). A second try continues.
- The default seccomp profile of Podman allows more system calls than the profile of Docker, for example `unshare` and `mount`.
- `crun` 1.31 has CVE-2026-133553. `notmpcopyup` should avoid the affected code until Arch ships 1.32.
- Container root is your host user. The agent must never run as root.
- An escape as your user can read the real tokens in the folder of the proxy.
- Podman has its own store. Copy the volume `sandbox-home` from Docker one time.

Research: [podman-quadlet-devcontainer](../../../docs/research/podman-quadlet-devcontainer.md). Tracking issue: #826.
