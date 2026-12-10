# Security controls of the agent sandbox

## The idea

- Each container has its own set of controls.
- The proxy is the only way out for the agents. It allows listed hosts only. An unlisted host gets `403`.
- The BuildKit socket of the host is a second way out, for your shell only. nono blocks it for the agents.
- nono runs each AI agent inside the container. The agent reaches only the paths of its profile.
- The real tokens stay in the agent proxy. The agent holds placeholders.

## The picture

![The security controls of the agent sandbox](diagrams/security-controls.svg)

The diagram shows each control in the container that has it.

## Notes on the controls

- **No route out.** The internal network has no route to the Internet or to the host. A tool that ignores `HTTPS_PROXY` gets `network unreachable`.
- **Container.** `runc` with the default seccomp and AppArmor profiles, no capabilities, `no-new-privileges` and a read-only root file system. The container shares the host kernel.
- **nono.** `configs/nono-agent.json` lists the paths of the agent. nono denies the rest, the Unix sockets outside the profile, signals to your processes, and each TCP connection but one to port 18080. The agent cannot listen on a TCP port. Details: [The agent in nono](../README.md#the-agent-in-nono).
- **BuildKit socket.** The host `buildkitd` socket is at `/run/buildkit/buildkitd.sock`, read-only. Each process outside nono can build with it: your shell, VS Code and its extensions, the git hooks. A build runs code in the host `buildkitd` worker: your host user with a rootless `buildkitd`, host root with a rootful one. The proxy does not see the socket, the `RUN` steps or the base-image pull. The socket runs builds only, not the Docker API, so it cannot start a container or mount the token files. nono blocks the socket for the agents with `af_unix_mediation` and `filesystem.deny`. That check is a seccomp notifier, not Landlock: a live race won about 25% of the time, so a deliberate program can reach the socket. The kernel fix waits for nono ([nono #2080](https://github.com/nolabs-ai/nono/issues/2080), [nono PR #2391](https://github.com/nolabs-ai/nono/pull/2391)). Details: [ADR 0005](adr/0005-host-buildkit-for-your-shell.md).
- **Files that you run.** `core.hooksPath` points to read-only hooks. `MISE_PARANOID` asks you to trust a mise config again after each edit.
- **Git credentials.** `compose.yaml` clears all git credential helpers, then adds one that gives the `GH_TOKEN` placeholder. A helper that Zed or VS Code writes into the git config does not run, so no editor can give a host credential to git in the container.
- **Path rules.** The agent proxy checks the path of each URL. A merge, a file removal, a gist, a fork and GraphQL get `403`.
- **Private addresses.** The agent proxy refuses to connect to the loopback, the LAN, the host and the cloud metadata address. The list is `upstream_deny_cidrs` in `policy/agent.yaml`.
- **TLS.** Each new proxy gets a new CA. The agent trusts only this CA.
- **Tokens.** The tokens are files in a tmpfs folder, `$XDG_RUNTIME_DIR/sandbox-secrets`. Your user, root and the proxy can read them. The service `secrets-cleanup` deletes them when the sandbox stops or goes down. A close of the VS Code window stops the sandbox, so it deletes them too. A hard kill of the containers skips this. Then they stay until the next clean stop, the end of your last login session or a reboot. A recreate of `secrets-cleanup` also deletes them. A running proxy keeps its values. A proxy that is made again at the same time does not start, and `devcontainer up` writes new files.
- **Bitwarden login state.** `bws` saves none: `init.sh` gives it `configs/bws.toml`. The access token stays on disk only in the file of systemd-creds, bound to this host and your user. Each process of your host user can decrypt it.
- **Managed settings.** `compose.yaml` mounts `configs/managed-settings.json` read-only at `/etc/claude-code/managed-settings.json`. Claude Code gives it the highest precedence, so a file in the clone cannot override it. The agent cannot edit it.
- **Audit log.** `docker logs -f sandbox-proxy-1` shows each request.
- **Limits.** `compose.yaml` limits the memory, the CPUs and the processes of each container. No container uses swap.
- **Session.** The volume `sandbox-home` keeps the clone, the logins and the histories. The volume `sandbox-cache` keeps the tool caches.

## Where each part is in the repo

- `../compose.yaml`: the limits, the capabilities and the read-only mounts.
- `../policy/agent.yaml`: the allowlist and the path rules.
- `../configs/nono-agent.json`: the nono profile of the agents.
- `../init.sh`: the CA and the token files.

## What comes next

- [Networking](networking.md)
- [Flows](flows.md)
