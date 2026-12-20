# nono as the process sandbox for Claude

Question: Can nono sandbox Claude Code alone in the agent container on `runc`, with iron-proxy for egress?

Source: the nono README and docs (read on 2026-12-07): https://github.com/nolabs-ai/nono , https://nono.sh/docs/cli/internals/landlock.md , https://nono.sh/docs/cli/internals/security-model.md , https://nono.sh/docs/cli/features/networking.md , https://nono.sh/docs/cli/clients/claude.md , https://nono.sh/docs/cli/operations/containers.md , https://nono.sh/docs/cli/getting_started/installation.md
Related: [nono-docker-socket-block](nono-docker-socket-block.md): the kernel source for the race of the Unix socket check, and the upstream Landlock ABI 9 fix in nono #2080 (2026-12-09).
Related: [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md): the managed Claude Code hooks are child processes of Claude, so they also run in nono.
Related: [nono-deny-and-buildx-builder](nono-deny-and-buildx-builder.md): `filesystem.deny`, and the required group `deny_credentials` that denies `~/.docker`.
Related: [agent-sandbox-startup-time](agent-sandbox-startup-time.md): the start time that nono adds, measured on 2026-12-07.
Related: [agent-sandbox-single-container](agent-sandbox-single-container.md): one container instead of agent and iron-proxy was tested and rejected (2026-12-07).
Related: [nono-enforcement-and-network](nono-enforcement-and-network.md): the kernel mechanisms, and the proof that the nono proxy is off.
Related: [nono-tcp-port-rules](nono-tcp-port-rules.md): the profile now limits TCP to the proxy port. This replaces "nono needs no network policy" for local ports.
Related: [herdr-with-nono](herdr-with-nono.md): the guidance of both projects for the Herdr setup, and the Herdr socket test.
Related: [agent-sandbox-claude-process-sandbox](agent-sandbox-claude-process-sandbox.md) measured `bwrap` and Landlock on this host. This note adds the nono facts and a nono spike.
Related: [rootless-docker-for-the-sandbox](rootless-docker-for-the-sandbox.md): nono also works under rootless Docker. Landlock works in any user namespace.

## Answer

- Yes in a throwaway container. nono needs no root, no capability and no user namespace. So the container can keep the default Docker seccomp and AppArmor profiles. `bwrap` cannot. [docs] [inference]
- Turn on `af_unix_mediation: pathname`. Without it, Claude can connect to `ssh-agent.sock` and the VS Code sockets. [docs]
- Keep iron-proxy as the egress control. Do not use the nono proxy. [inference]
- nono is before version 1.0, and its docs say it is "not an escape-proof sandbox". [docs]

## Facts

| Fact | Source |
|---|---|
| Latest release v0.83.0, released 3 December. Apache-2.0. "In the lead-up to a 1.0 release". | [docs] https://github.com/nolabs-ai/nono |
| "nono runs entirely unprivileged — no root, no `CAP_SYS_ADMIN`, no setuid." | [docs] security-model.md |
| Landlock is the core. A static seccomp filter is added on every kernel. Namespaces only with `--isolate`. | [docs] networking.md, security-model.md |
| `--isolate` needs user namespaces. Default container seccomp profiles refuse them, and nono then exits. | [docs] security-model.md |
| nono detects the highest Landlock ABI. ABI 6 (kernel 6.12) scopes signals and abstract Unix sockets. | [docs] landlock.md |
| Unix sockets by path: mediation is "off by default". With `"linux": {"af_unix_mediation": "pathname"}`, nono returns `EACCES` for a denied connect through seccomp user notification. A multi-threaded process can race an allowed connect. | [docs] landlock.md |
| Landlock network rules match TCP ports, not IP addresses. | [docs] networking.md |
| The nono proxy can chain to an upstream proxy (`--upstream-proxy`). Trust of a custom CA for the upstream proxy is not stated. | [docs] networking.md |
| Claude profile: the signed pack `nolabs-ai/claude`, pulled from a registry at the first run. It allows the work folder, `~/.claude`, `~/.claude.json`, `~/.vscode`, `~/.config/Code` and `~/.local/share/claude`. | [docs] clients/claude.md |
| "Child processes inherit the restrictions." So Bash, hooks and MCP servers inherit them. | [docs] landlock.md. The second sentence is [inference]. |
| `stat` and `access` are not trapped, so the child can list the file tree. | [docs] security-model.md |
| "The result is not an escape-proof sandbox." For hostile code: "use a suitable container or microVM as the perimeter". | [docs] security-model.md |
| No third-party audit is stated. | [docs] README |

## Effect on the design

- The container is the outer wall, as nono recommends. On `runc` it shares the host kernel, but it keeps the default seccomp and AppArmor profiles. [inference]
- The container network already limits egress to iron-proxy. So nono needs no network policy, and Claude keeps `HTTPS_PROXY` and the proxy CA. [inference]
- nono pulls the pack at the first run. Put a custom profile in the image. The pack allows `~/.vscode` and `~/.config/Code`, which this design does not need. [inference]
- `qwen-code` also needs nono. [repo] `.devcontainer/agent/tools/agents.toml`

## Spike in a throwaway container

nono v0.83.0 in the agent image, on `runc`, as user `agent`, with `--cap-drop ALL`, `no-new-privileges`, a read-only root, no network, and the default seccomp and AppArmor profiles. Files: [nono-spike/](nono-spike/). [measured]

| Test | Result |
|---|---|
| `nono setup --check-only` | Landlock V6. Signal and abstract socket scoping enforced. |
| Supervised mode starts under the default Docker profiles | yes |
| Connect to a Unix socket by path outside the sandbox, with `af_unix_mediation: pathname` | `EACCES`. Without nono: connected. |
| Signal to an outer process | `Operation not permitted` |
| Read `/proc/PID/environ` of an outer process | denied |
| Write the work folder | yes |
| Read a folder outside the rules, or the home | denied |
| `cp` and `chmod` in a child shell | work. The command block applies to the first command only. |
| Write `/tmp` | allowed by the default group `system_write_linux` |
| 20 starts of `nono run -- true` | 1.9 s, about 94 ms each |

- nono writes a session folder in `~/.local/state/nono`. With a read-only home, each `nono run` fails. [measured]
- The default profile denies shell configs, shell history and credential files. These groups are "required". [measured] `nono profile groups`

## Live test through iron-proxy

A one-off agent from `docker compose run`, on `runc`, on the sandbox network at `10.200.0.6`, with the live iron-proxy. Its home was a tmpfs, not the home volume. Profile: [nono-spike/claude-profile.json](nono-spike/claude-profile.json). [measured]

| Test | Without nono | In nono |
|---|---|---|
| GitHub API with the placeholder token | HTTP 200 | HTTP 200 |
| `git ls-remote`, `git push --dry-run` | OK | OK |
| `kubectl get namespaces` | OK | OK |
| `claude mcp list`: drawio, flux-schema-catalog, github, kubernetes | all connected | all connected |
| `claude -p` | OK | OK |
| `claude -p` with the GitHub MCP tool `get_me` | OK | OK |
| `claude -p` with the Bash tool and `mktemp` | OK | OK, with `TMPDIR=/tmp/agent` |
| `ls ~/.ssh` | not tested | denied |

Profile traps: [measured]

- nono refuses a grant of `~/.local/state`. It holds the nono state.
- nono refuses a grant of `~/.config`. Landlock cannot apply the default denies under it.
- The default group `system_write_linux` lets the child write `/tmp`, not read it. Claude then cannot use `/tmp/claude-<uid>`. Set `TMPDIR` to a granted folder.
- The group `user_caches_linux` grants read and write on all of `~/.cache`. Do not include it.

Escape paths that the profile must close: [inference]

- A file that the user later runs outside nono. Examples: `~/.cache/shell-init`, which `~/.bashrc` loads, and the mise trust list in `~/.local/state/mise`.
- The clone and the worktrees. Claude can write `.git/hooks` and `mise.toml`. The user's `git` and `mise` run them outside nono.

## The builder without gVisor

- Rootless BuildKit in a `runc` container needs `seccomp=unconfined` and `apparmor=unconfined`. `systempaths=unconfined` is also needed, or the flag `--oci-worker-no-process-sandbox`. [doc] https://github.com/moby/buildkit/blob/v0.35.1/docs/rootless.md
- The `overlayfs` snapshotter needs kernel 5.11 or later. [doc] same page
- Today gVisor gets each system call of a build step. On `runc`, a build step from the agent can make any system call to the host kernel. [repo] `.devcontainer/compose.yaml` [inference]

## Live agent on `runc`

`nono-spike/up.sh` recreated `sandbox-agent-1` on `runc`, with the home volume and the default profiles. [measured]

| Start of | gVisor (handoff) | `runc` |
|---|---|---|
| `herdr --version` | 495 to 613 ms | 49 to 69 ms |
| `bash -lic true` | 214 to 256 ms | 59 to 77 ms |
| `claude --help` | 349 to 556 ms | 177 to 209 ms |
| `claude --version` through the nono wrapper | — | 253 ms |

- In nono: the 4 MCP servers connected, `claude -p` worked, and the Bash tool ran `git` and `kubectl`. The Bash tool got "Permission denied" for `~/.ssh`, `~/.cache/shell-init` and `~/.local/state/mise`.
- Claude binds Unix sockets in `$TMPDIR/cc-socks`. With `af_unix_mediation`, grant it with `unix_socket_dir_bind`.
- `mise activate` puts the tool folders first in `PATH` of an interactive shell. A wrapper folder must come after it in `~/.bashrc`.
- `herdr agent start --kind claude` types `claude` at the shell prompt of the pane. So the wrapper also covers `herdr`. [doc] `herdr agent start --help`
- A profile in a file bind mount keeps the old content after `sed -i`. Mount the folder.

## End-to-end test of the final setup

The image of branch `sandbox-nono-runc`, built as CI builds it, ran from `devcontainer up` on `runc`. [measured] Script: `nono-spike/e2e.sh`.

| Start of | Time |
|---|---|
| `herdr --version` | 53 to 65 ms |
| `bash -lic true` (a Herdr pane) | 82 to 83 ms |
| `bash -ic true` | 56 to 62 ms |
| `git status --short` | 18 to 26 ms |
| `nono run -- true` | 134 to 167 ms |
| `claude --version`, direct | 15 to 19 ms |
| `claude --version` in `nono run` | 409 to 457 ms |
| `claude --version` in `nono wrap` | 59 to 93 ms |
| `herdr agent start --kind claude` | 3.8 s, to an idle prompt |

- The start time of `nono run` grows with the size of the program: `true` 150 ms, `herdr` (29 MB) 180 ms, `node` (122 MB) 240 ms, `claude` (409 MB) 420 ms. `--no-audit` and `NONO_TRUST_OVERRIDE` save less than 40 ms. A `-vvv` trace shows the gap between "Landlock available" and "Executing". [measured]
- `nono wrap` refuses `linux.af_unix_mediation = "pathname"`: "direct exec cannot run the seccomp supervisor". Without that check, the agent can connect to each socket that it can see. [measured]
- The supervisor of `nono run` is not dumpable, so `/proc/<pid>/environ` of nono belongs to root. Herdr cannot read `HERDR_AGENT` from nono, and lists no agent after the first second. [measured]
- Herdr takes the hint from the foreground process: "Set HERDR_AGENT=<agent> on the wrapper command". [doc] https://raw.githubusercontent.com/herdrdev/herdr/v0.9.5/docs/next/website/src/content/docs/agents.mdx
- A parent `sh -c 'nono run ... -- claude "$@"'` with `HERDR_AGENT=claude` fixes it. Herdr then shows `working`, `done` and `idle`. Debian `dash` keeps `sh` as the parent. [measured]
- nono gives the agent its own terminal and session. With native detection and with `child-groups`, Herdr finds the agent through the hint. On `runc`, `HERDR_PROCESS_DETECTION` is not needed. [measured]
- The Herdr integration for Claude reports to the Herdr socket. It is not installed here. A grant of that socket lets the agent send text to the panes of your shell. [doc] same page, `integrations.mdx` [inference]
- In nono, through the proxy: GitHub API `200`, `git ls-remote`, `git push --dry-run`, `kubectl get ns`, the 4 MCP servers, `claude -p`. An unlisted host gets `403` from the allowlist. A request without the proxy cannot resolve the host name. [measured]
- Blocked in nono: an outer Unix socket, a signal to your process, the environment of your process, `~/.ssh`, a write of `~/.bashrc`, `~/.cache/shell-init`, your mise state and the git hooks. [measured]
- `MISE_PARANOID=1`: a `mise.toml` that the agent wrote is not trusted in your shell. The read-only hooks in `core.hooksPath` run prek. [measured]

## Not checked

- Why the start time of `nono run` grows with the size of the program.
