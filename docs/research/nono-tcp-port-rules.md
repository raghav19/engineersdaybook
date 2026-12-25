# nono TCP port rules in the agent sandbox

Question: which nono profile rule lets the agents reach only the agent proxy, and stops them from listening on a TCP port?
Source: tests in the running agent container on 2026-12-07, with nono 0.83.0 on kernel 6.12.121, and the help and the profile schema of that nono (`nono run --help`, `nono profile schema`).
Related: [nono-enforcement-and-network](nono-enforcement-and-network.md): the enforcement, and why a port rule alone cannot force the proxy.
Related: [nono-native-devcontainer](nono-native-devcontainer.md): PR #617 removed this port rule. So the agents can reach each TCP listener on the container loopback. `--isolate net,loopback` would close that, but it needs `unshare`, which the Docker seccomp profile blocks.
Related: [nono-native-devcontainer](nono-native-devcontainer.md), section 12: the port rules do not work with `linux.isolate.network`, and nono ignores the port in `allow_domain`.

## Answer

`"network": { "connect_port": [18080] }` does both. The agent connects only to TCP port 18080, and it cannot listen on a TCP port. iron-proxy decides which hosts the agent reaches through that port.

## What changed

[agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md) said that nono needs no network policy, because the container network limits egress to iron-proxy. That is true for the Internet. It does not cover the local ports of the container. An agent could listen on a port, and you could forward that port to your browser. [inference]

## The tested rules

Each test used a copy of `configs/nono-agent.json` with one `network` value. The probe tried to listen on loopback ports, also on a free port that the kernel picks, and to connect to the proxy. [measured]

| `network` value | Listen on a port | Connect to the proxy |
|---|---|---|
| none (the old profile) | allowed | allowed |
| `{"listen_port": [49999]}` | allowed on every port that was free | allowed |
| `{"connect_port": [18080]}` | denied on every port | allowed |
| `{"connect_port": [18080], "listen_port": [49999]}` | denied on every port | allowed |
| `{"block": true, "open_port": [18080, 49999]}` | allowed on 49999 only | allowed |

`listen_port` alone limited nothing. Check a port rule with a probe, not only with `nono profile validate`. [measured]

## Tools under the new profile

- A connection from the agent to a local server on port 8000 failed. With the old profile it got `200`. [measured]
- `git ls-remote`, `kubectl get --raw /version` and `claude -p` worked. [measured]
- A request to `api.github.com` got `200`. A request to a host that is not on the allowlist got `403` from the proxy. [measured]
- `qwen -p` got `401 Invalid API-key` with the old profile and with the new profile, so the rule is not the cause. [measured]

## Limits

- Landlock filters TCP by port, not by address. The internal Docker network limits the addresses. [doc] See the related note.
- Landlock does not filter UDP. [doc] See the related note.
- The rule applies only to the processes in nono. Your shell, VS Code and its extensions have no limit. [inference]

## Not checked

- An interactive agent session, an MCP server that listens on a port, and a test suite that uses `localhost`.
