# Process sandbox for Claude in place of gVisor

Question: Can the agent container run on `runc` for speed, with only Claude Code in a process sandbox? What does gVisor cost in speed on this host?

Source: Claude Code docs, the `sandbox-runtime` README, the Linux Landlock guide and the docs of nono and landrun (fetched 2026-12-07). Measurements on the Debian host of the sandbox on 2026-12-07.

Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): the nono docs. nono needs no user namespace, so the container keeps the default profiles.

Related: [microvm-vs-gvisor-agent-sandbox](microvm-vs-gvisor-agent-sandbox.md) says to stay on gVisor. This note measures the speed cost of that choice. It does not change the decision.
Related: [rootless-docker-for-the-sandbox](rootless-docker-for-the-sandbox.md): "Landlock cannot block Unix sockets by path" is true only for kernel 6.12. Kernel 7.3 on this host has Landlock ABI 11, and ABI 9 adds `LANDLOCK_ACCESS_FS_RESOLVE_UNIX`.

## Answer

- It is possible with `bwrap` or with `srt claude`. The built-in `/sandbox` is not enough.
- `bwrap` needs weaker Docker profiles for the whole container.
- Landlock keeps the profiles, but cannot block Unix sockets by path on this kernel.
- The owner prefers `bwrap` on `runc`. The design is not built.

## Speed: `runc` and gVisor

Same image, 8 CPUs, 6 GB, no network, no volumes. Median of 3 runs, in ms. The processes ran as uid 0. [measured]

| Test | `runc` | gVisor (`runsc-uds`, release-20261130.0) |
|---|---|---|
| 50 starts of `/bin/true` | 93 | 1235 |
| 50 subshells | 59 | 969 |
| `prmt` prompt render | 3 | 33 |
| `sk --version` | 4 | 49 to 55 |
| History pipeline into `sk -f` (not the real Ctrl-R widget) | 26 | 215 |
| `git status`, 400 files | 11 | 75 |
| `sk` through a `mise` shim | 80 | 465 |

The test does not cover the home volume or `herdr`.

## What each sandbox covers

| Fact | Source |
|---|---|
| "The sandbox covers shell commands only. Claude's file tools, MCP servers, and hooks run outside it." | [docs] https://code.claude.com/docs/en/sandboxing |
| "Running Claude Code through the runtime constrains the session's tools, hooks, and MCP servers as well as shell commands." The command is `srt claude`. | [docs] https://code.claude.com/docs/en/sandbox-environments |
| The runtime is a "beta research preview". | [docs] same page |
| The built-in sandbox is "the only approach Claude Code enforces itself". So `srt claude` is a convention: a plain `claude` runs outside it. | [docs] same page. The second sentence is [inference]. |
| Linux needs `bubblewrap` and `socat`. | [docs] https://code.claude.com/docs/en/sandboxing |
| "Unprivileged containers need `enableWeakerNestedSandbox`" | [docs] https://code.claude.com/docs/en/sandbox-environments |
| On that option: "This option considerably weakens security and should only be used in cases where additional isolation is otherwise enforced." | [docs] https://github.com/anthropic-experimental/sandbox-runtime/blob/main/README.md |

The agent image has no `bwrap` and no `socat`. [measured]

## Namespaces in a hardened `runc` container

`unshare` as user `agent`, with `--cap-drop ALL` and `no-new-privileges`. [measured]

| Docker profiles | User namespace | Mount namespace | New `/proc` |
|---|---|---|---|
| default seccomp and AppArmor | blocked | blocked | blocked |
| seccomp off | OK | blocked | blocked |
| AppArmor off | blocked | blocked | blocked |
| seccomp and AppArmor off | OK | OK | blocked |
| also `systempaths=unconfined` | OK | OK | OK |

- A process sandbox needs the first two columns, so both profiles must change. [inference]
- A custom profile can be narrower than "off". Not tested.

## `bwrap` 0.12.0 on `runc`

As user `agent`, `--cap-drop ALL`, `no-new-privileges`, read-only root, no network. The sandbox had its own `/tmp` and home, one writable work folder, and `--unshare-user --disable-userns`. [measured]

- Default Docker profiles: `bwrap` does not start.
- seccomp and AppArmor off: `bwrap` starts with `--ro-bind /proc /proc`. It cannot mount a new `/proc`.
- Also `systempaths=unconfined`: `--unshare-pid --proc /proc` works.

| Inside the sandbox | Bound `/proc` | New PID namespace |
|---|---|---|
| `kubectl`, `flux`, `git` run | yes | yes |
| Write the work folder | yes | yes |
| See a Unix socket in the outer `/tmp` | no | no |
| Read the real home | no | no |
| Read the environment or root of an outer process | no | no |
| Signal an outer process | yes | no |
| Make another user namespace | no | no |

One `bwrap` start took 4 to 7 ms. Not tested: Claude Code itself, MCP servers, plugins, `mise` shims, `herdr`, the proxy network, narrower profiles.

## Landlock on the same host

Kernel 6.12.38, Landlock ABI 6, default Docker profiles, user `agent`. [measured]

- Denied: files outside the rules, a TCP port outside the rules, signals, `/proc/PID/environ` of an outer process, abstract Unix sockets.
- Allowed: a Unix socket by path in a folder outside the rules, and UDP.
- Control of Unix sockets by path starts at ABI 9. [docs] https://docs.kernel.org/userspace-api/landlock.html
- nono adds a seccomp filter for this gap and for UDP. It is before version 1.0. [docs] https://nono.sh/docs/cli/features/networking and https://github.com/nolabs-ai/nono . Not run here.
- landrun uses Landlock only, so it cannot close the gap on ABI 6. [docs] https://github.com/Zouuup/landrun

## Sockets in the running agent container

These Unix sockets listened in `sandbox-agent-1` with VS Code attached: `ssh-agent.sock`, `git.sock`, `vscode-git-*.sock`, `vscode-ipc-*.sock`, `vscode-remote-containers-ipc-*.sock`, `X0`. [measured] No connection to them was made. What each one lets the agent do is not checked.

## Effect on the current design

- These controls of the `agent` service do not depend on gVisor: internal network, egress proxy, placeholder tokens, read-only root, `cap_drop: [ALL]`, `no-new-privileges`. [repo] `.devcontainer/compose.yaml`
- On `runc`, the agent shares the host kernel. [inference]
- `configs/managed-settings.json` allows all `Bash` commands. [repo]
- The image also has `qwen-code`. `srt claude` does not cover it. [repo] `.devcontainer/agent/tools/agents.toml`

## Not checked

- Whether a `herdr` server inside the sandbox keeps the worktree workflow.
- Whether `srt` can send its traffic through iron-proxy with the proxy CA.
- Whether Claude Code, its plugins and the MCP servers work inside `srt`.
- The speed of Claude under `srt`.
