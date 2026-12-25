# nono enforcement and network in the agent sandbox

Question: how does nono enforce its limits in the kernel, and does it add a network path next to iron-proxy?
Source: the nono docs, read on 2026-12-07: https://nono.sh/docs/cli/internals/landlock.md , https://nono.sh/docs/cli/internals/security-model.md , https://nono.sh/docs/cli/features/networking.md , https://nono.sh/docs/cli/features/supervisor.md , https://nono.sh/docs/cli/usage/flags.md
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): the tests of the setup.
Related: [nono-tcp-port-rules](nono-tcp-port-rules.md): the profile now has a `network` key that limits TCP to the proxy port.
Related: [nono-native-devcontainer](nono-native-devcontainer.md): nono 0.84.0 network, namespace and credential features compared with iron-proxy. iron-proxy stays.

## Answer

nono limits a process with Landlock and seccomp, in the host kernel. It adds no network path. Its proxy and its approval prompts are off, and the sandbox profile does not turn them on. The Docker internal network is what forces all traffic through iron-proxy.

## Enforcement

- Landlock limits files by path. Landlock V6 also scopes signals and abstract Unix sockets. A process cannot remove the limits, and its children get them. [doc]
- A seccomp filter with user notification lets the supervisor check `connect` on pathname Unix sockets. This is opt-in: `linux.af_unix_mediation`. [doc]
- nono needs no root, no capability and no setuid. [doc]
- The kernel is shared with the host. The docs call nono "a capability model, not a VM model". A kernel exploit escapes it. [doc]
- A process in nono has 2 seccomp filters, and your shell has 1, the filter of Docker. Both have no effective capability. [measured]

## Network

- "By default the sandboxed process has unrestricted network access." [doc]
- The nono proxy starts only with domain filters, credential injection or a network approval backend. [doc]
- Capability elevation, the approval prompt for files, is "disabled by default". [doc]
- `configs/nono-agent.json` has no `network` key and no `capability_elevation`. A dry run says "outbound allowed". [measured]
- The agent has the same `HTTPS_PROXY` as your shell, and no `NONO_PROXY` variable. No nono proxy process runs. The only TCP listener was `127.0.0.11`, the Docker resolver. [measured]
- From nono, a connect to a public address gives "Network is unreachable", and a connect to the gateway gives "No route to host". [measured]
- Landlock filters TCP by port only, not by address, and does not filter UDP. So nono alone could not force this proxy. [doc]
- The nono CLI has an automatic update check. `NONO_NO_UPDATE_CHECK` turns it off. The sandbox does not set it. The proxy log showed no request to a nono host. [doc] [measured]

## Other

- `claude` in `~` does not start: `--allow-cwd` would grant a folder that holds denied paths, and nono refuses. Start the agent in a project folder. [measured]
- https://ai-tldr.dev/tools/nono/ gave HTTP 403, so its claims are not checked.

## Not checked

- If the update check ignores `HTTPS_PROXY`. A call that ignores it fails, because the network has no route.
