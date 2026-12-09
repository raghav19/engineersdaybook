---
status: accepted
---

# nono on runc, not gVisor

The agent container ran on gVisor. Each process start in it took about 10 times longer than on `runc`, so the terminal, Ctrl-R and Herdr felt slow. This decision moves the agent container to `runc`, the Docker default, and runs each AI agent in [nono](https://nono.sh), a process sandbox. It removes gVisor and the builder. It replaces the gVisor part of [ADR 0002](0002-compose-over-quadlet.md). [ADR 0005](0005-docker-socket-for-your-shell.md) gives your shell the host Docker socket again.

## Decision

- The agent container and the proxy run on `runc`. `compose.yaml` sets no `runtime`.
- nono runs Claude Code and Qwen Code. A mise `[shell_alias]` starts each one with the profile `configs/nono-agent.json`. Your shell, VS Code and Herdr run outside nono.
- The profile lists the paths of the agent. nono denies the rest, the Unix sockets outside the profile and signals to other processes.
- The proxy, the internal network, the placeholder tokens and the container hardening stay as they were.
- The builder, its proxy and its socket are gone. CI builds the images.
- `core.hooksPath` points to read-only hooks, and `MISE_PARANOID` is on. The agent cannot plant a hook or a trusted mise config that your shell runs outside nono.
- The volume `sandbox-cache` holds `~/.cache`.

## Why

- **Speed:** on `runc`, `herdr --version` starts in about 50 ms and `bash -lic true` in about 70 ms. On gVisor they took about 550 ms and 230 ms.
- **The agent and you:** in one gVisor container, the agent reached your SSH agent, the VS Code sockets and your processes. nono blocks them.
- **No weaker Docker profiles:** nono needs no root, no capability and no user namespace. The container keeps the default seccomp and AppArmor profiles.
- **The builder:** rootless BuildKit on `runc` needs `seccomp=unconfined` and `apparmor=unconfined`. A build step of the agent could then make any system call to the host kernel.

## Considered options

- **Keep gVisor.** Secure against kernel bugs, but slow for each process start.
- **`bubblewrap` for the agent.** It needs user namespaces, so the whole container needs weaker seccomp and AppArmor profiles.
- **Landlock alone, for example landrun.** It cannot block a Unix socket by path on kernel 6.12.
- **The builder on `runc`.** Simple, but a build step reaches the host kernel with no syscall filter.

## Consequences

- The container shares the host kernel. A kernel bug can give an attacker your host user and the real tokens in `$XDG_RUNTIME_DIR/sandbox-secrets`. gVisor stopped this.
- nono is before version 1.0 and has no outside audit.
- A path that the agent needs and the profile does not list gets `Permission denied`. You add it to the profile.
- `claude` and `qwen` start in nono only through the alias. `/opt/mise/shims/claude` runs outside nono.
- The agent can still edit the prek config and `.git/config` of the clone. Your git runs them outside nono. You read them in each diff.
- No image build in the sandbox. A change of an image goes through CI.
- On the host, remove the `runsc-uds` and `runsc-builder` entries from `/etc/docker/daemon.json`, and remove `/usr/local/bin/runsc`.

Research: [agent-sandbox-nono-for-claude](../../../docs/research/agent-sandbox-nono-for-claude.md).
