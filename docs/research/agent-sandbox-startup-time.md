# Start time of Claude Code in nono

Question: How long does Claude Code take to start in the agent sandbox, and what sets that time?

Source: measurements on this host on 2026-12-07 (kernel 6.12.38, `runc`, nono 0.83.0, Claude Code 2.1.337). The checksum step is in the nono source, `crates/nono-cli/src/execution_runtime.rs`, `compute_executable_identity`: https://github.com/nolabs-ai/nono . The rule for plugins from a folder: https://code.claude.com/docs/en/plugins/mods/admin.md
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): why the agents run in nono.

## Answer

A start of 1 second or less is not reliable with Claude Code in nono on this host. The user accepts the cost of nono (2026-12-07), because the container also runs without root and without capabilities.

All times are from the command to the prompt, in a terminal.

| Case | In nono | Without nono |
|---|---|---|
| Files in the page cache, quiet host, 3 runs | 1.1 to 1.35 s | 0.77 to 0.87 s |
| Files in the page cache, a k3d cluster also runs, median of 5 | 2.45 s | 1.58 s |

| First `claude` of a new container | Time |
|---|---|
| Plugins with a `github` source: Claude Code fetches them first | 8.0 to 11.6 s |
| Plugins with a `directory` source in the image | 1.9 to 2.9 s |

## Facts

| Fact | Tag |
|---|---|
| `nono run` computes a SHA-256 of the program before each start. `openssl` needs 0.35 to 0.46 s for the 408 MB Claude program. I found no switch for this step. | [source] [measured] |
| `nono run -- true` takes about 130 ms. | [measured] |
| `claude --version` takes 16 ms without nono and about 430 ms in nono. | [measured] |
| `claude --safe-mode` (no plugins, hooks or MCP servers) did not start faster. | [measured] |
| With the Claude and nono programs only on disk, a start took 2.3 to 4.1 s. A read of both before the start gave 1.5 to 2.5 s. | [measured] |
| `nono wrap` does not start the supervisor, but it cannot mediate Unix sockets. The sandbox does not use it. | [doc] |

## Not checked

- A start after a host reboot.
- The drawing time of the VS Code window.
- A first start on a new home volume, with the first screens of Claude Code.
- Other nono versions.
