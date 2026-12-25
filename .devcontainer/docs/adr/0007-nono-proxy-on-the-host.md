---
status: rejected
---

> Rejected on 2026-12-25, after a test on the host. `nono proxy` was slower than iron-proxy, and it needs one AWS route for each service. iron-proxy in its container already stops the planted git config: the program gets placeholders only. iron-proxy stays in its container: [ADR 0004](0004-keep-two-containers.md). The results are in section 15 of the research note.

# The nono proxy on the host replaces iron-proxy

`nono proxy` runs on the host as a `systemd --user` service. It holds the credentials and the egress rules, and it is the only way out of the devcontainer. The iron-proxy container, the token files and `secrets-cleanup` go away. The sandbox stays one devcontainer with one clone and all the development tools. This decision replaces [ADR 0004](0004-keep-two-containers.md) and the proxy part of [ADR 0003](0003-nono-on-runc.md).

## Decision

- **Way out.** The network of the devcontainer stays internal. The agent, your shell, VS Code and Herdr use the host proxy, with the same rules. A client needs the proxy password.
- **Rules.** The nono profile of the proxy limits the host, the method and the path. GitHub writes go only to issues, pull requests and pushes of this repository. AWS has one rule for each service, and reads only.
- **Credentials.** nono runs a command on the host for each credential and keeps the value in memory. The devcontainer has placeholders only.
- **AWS.** The role is read only. Admin work, for example `terraform apply`, runs on the host.
- **The agent.** It also runs in nono in the devcontainer, with its file limits. Command rules (`rm`, `terraform destroy`) stop mistakes. They are not a security boundary.
- **Docker.** Rootful Docker stays for now. [ADR 0006](0006-rootless-docker.md) waits.

## Why

- **The wall must be outside the devcontainer.** The agent and your tools share one clone. The agent can write a git config that starts a program. Your next `git status` runs that program outside nono. In a test with the nono proxy in the devcontainer, the program got a token and an open network. With the proxy outside, it got neither.
- **No token files.** iron-proxy reads token files in RAM, and a separate container deletes them. nono gets each credential with a command and keeps it in memory.
- **Fewer parts.** One container in place of three, and one tool for the file limits and the egress rules.

## Considered options

- **Keep iron-proxy** (the design until now). It gives the same protection. It needs two more containers, token files, and a timer for the GitHub token.
- **The nono proxy in the devcontainer, for the agent only.** Your tools get an open network. Rejected: a planted program gets the credentials.
- **The same, with `git` of your shell in nono.** Rejected: it adds isolation to the tools. `git status` went from 1 ms to 126 ms.
- **The same, with a second clone for the agent.** Rejected: two clones are too complex to work with.
- **The same, with `.git/config` blocked for the agent.** nono refuses a deny rule in a writable folder. A mask breaks `git`. The agent can also make a new `.git` folder.
- **Your tools on the host, the agent alone in the container.** Rejected: the devcontainer is the package of the development tools.
- **`nono proxy` in its own container.** Rejected: it keeps the second container and gives no more protection than iron-proxy.

## Consequences

- The proxy runs as your host user. A serious bug in nono has more effect there than in the container of iron-proxy. The systemd unit limits its access. nono is before version 1.0 and has no outside audit.
- The host needs nono, the service and one firewall rule. The rule opens the proxy port to the sandbox network.
- A planted program can still use the proxy inside its rules, for example to push a branch. `main` needs your approval.
- nono has no list of denied private addresses, and it ignores the port of an allowed domain. The allowlist is the limit.
- A new AWS service needs a new rule. iron-proxy has one rule for all of `*.amazonaws.com`.
- BuildKit stays a way out for your shell, as [ADR 0005](0005-host-buildkit-for-your-shell.md) says.
- The tests used a container in place of the host. The host service gets its own test before the switch.

Research: [nono-native-devcontainer](../../../docs/research/nono-native-devcontainer.md), sections 9 to 14. Tracking issue: #802.
