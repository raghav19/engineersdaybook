---
status: accepted
---

# iron-proxy runs on the host

iron-proxy stays the only way out of the devcontainer. It moves from a container to the host, as the systemd user service `sandbox-proxy`. The service gets the tokens itself, and systemd deletes them. The containers `proxy` and `secrets-cleanup` go away, and `init.sh` handles no token. This decision replaces [ADR 0007](0007-nono-proxy-on-the-host.md). The agent still runs in nono in the devcontainer.

## Why

- **The wall stays outside the devcontainer.** ADR 0007 has the reason: a git config that the agent writes can start a program in your shell. The program then gets placeholders only, and no direct way out.
- **The same experience as before.** We ran 46 commands through `nono proxy` on the host and through iron-proxy. nono needs about 140 AWS service names in place of one rule. It opens a new connection for each checked request, so `git ls-remote` took 1.2 s against 0.7 s.
- **Fewer parts.** One container in place of three. No cleanup container, no timer and no ACLs. systemd decrypts the Bitwarden token for the service only. It keeps the token files in a folder in RAM, and it deletes the folder at each stop, also after a crash.

## Considered options

- **`nono proxy` on the host** (ADR 0007). Rejected for the reasons above.
- **iron-proxy in its container, with `secrets-cleanup`** (the design until now). It gives the same protection. A crash of the containers leaves the token files in RAM, and `init.sh` must handle each token.

## Consequences

- The proxy runs as your host user. A serious bug in iron-proxy has more effect there than in a container with its own user. The service limits its access.
- `ufw` must deny incoming traffic. It stops the agent at the other ports of the host. Before, the bridge had no address on the host.
- `ufw` does not filter the calls from the proxy to the host. The rule for `kubernetes` allows port 6443 only. This needs iron-proxy 0.65 or later.
- The CA lives 365 days on disk, in a folder that only your user can read. A running agent still trusts the proxy after a restart of the proxy.
- The tokens stay in RAM for up to 6 minutes after the sandbox stops. Before, the cleanup container deleted them at the stop.
- Rootless Docker needs a new design for the network, because the bridge is then not on the host. [ADR 0006](0006-rootless-docker.md) waits.

Research: [nono-native-devcontainer](../../../docs/research/nono-native-devcontainer.md), section 15. Tracking issue: #802.
