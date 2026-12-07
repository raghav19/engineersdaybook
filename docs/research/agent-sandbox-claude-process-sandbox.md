# Process sandbox for Claude in place of gVisor

Question: Can the agent container run on `runc` for speed, with only Claude Code in a process sandbox? What does gVisor cost in speed on this host?

Source: Claude Code docs and the `sandbox-runtime` README (fetched 2026-12-07). Measurements on the Debian host of the sandbox on 2026-12-07.

Related: [microvm-vs-gvisor-agent-sandbox](microvm-vs-gvisor-agent-sandbox.md) says to stay on gVisor. This note measures the speed cost of that choice. It does not change the decision.

## Answer

- It is possible with `srt claude`. The built-in `/sandbox` is not enough.
- On this host it also needs weaker Docker profiles for the whole container.
- The owner has not decided.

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
- `bwrap` itself was not run. `unshare` stands in for it.

## Effect on the current design

- These controls of the `agent` service do not depend on gVisor: internal network, egress proxy, placeholder tokens, read-only root, `cap_drop: [ALL]`, `no-new-privileges`. [repo] `.devcontainer/compose.yaml`
- On `runc`, the agent shares the host kernel. [inference]
- `configs/managed-settings.json` allows all `Bash` commands. [repo]
- The image also has `qwen-code`. `srt claude` does not cover it. [repo] `.devcontainer/agent/tools/agents.toml`

## Not checked

- Whether `srt` can send its traffic through iron-proxy with the proxy CA.
- Whether Claude Code, its plugins and the MCP servers work inside `srt`.
- The speed of Claude under `srt`.
