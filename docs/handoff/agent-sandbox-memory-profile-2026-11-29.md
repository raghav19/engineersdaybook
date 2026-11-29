# Handoff: the memory profile of the agent sandbox

Date: 2026-11-29. Repo: `raghav19/engineersdaybook`. The index of all handoff documents is `docs/handoff.md`.
Read first: `.devcontainer/README.md` and the `agent` service in `.devcontainer/compose.yaml`.
Related: [`docs/research/agent-sandbox-memory-footprint.md`](../research/agent-sandbox-memory-footprint.md) (desk research, PR #429). That note read docs and source. This handoff measures a running container.

## Goal

The owner saw that the agent container used 3 GB or more with a few Herdr panes. The owner asked how to make it lighter.

## Result

The sandbox config needs no further change for this. Nothing in the image or in the settings lowers the memory of a Claude Code pane. The only levers are fewer panes and shorter sessions.

The container used 2.1 GB with 6 Claude panes, 8 idle shell panes and Herdr. The limit was 3 GB when I measured. PR #429 raised it to 4 GB (`mem_limit: 4g`, `compose.yaml:154`) and capped `/tmp` at 512 MB.

| Consumer | Count | Private memory |
|---|---|---|
| Claude Code panes | 6 | about 1.7 to 1.9 GB |
| Idle shell panes | 8 | about 175 MB (22 MB each) |
| Herdr (server and client) | 2 | 85 MB |
| TokenEconomizer waiter (python) | 1 | 20 MB |
| Claude Code binary, shared by all panes | 1 | 446 MB, counted once |

- A new Claude pane holds about 275 MB. A resumed idle pane holds 290 to 340 MB. A long session held 415 MB.
- The binary is 400 MB and the panes share one copy. Its pages are in the RSS of each pane, so RSS (about 700 MB) is the wrong number to read.
- A new bash with the sandbox setup holds 9 MB. The shell setup is not the cause of the 22 MB.

## Tests that did not help

Method: `claude -p` runs and idle TUI runs on a pty, 5 rounds with the variants interleaved. The metric is `Anonymous` from `/proc/<pid>/smaps`. The baseline spread is about 15 MB.

| Change | Effect on a pane |
|---|---|
| `BUN_OPTIONS=--smol` | none |
| `BUN_GARBAGE_COLLECTOR_LEVEL=1` or `2` | none (one early run of -70 MB was noise) |
| `BUN_JSC_forceRAMSize` (64, 256, 512 MB) | none |
| `BUN_JSC_gcMaxHeapSize=64 MB` | about -25 MB. Too small to use. |
| `NODE_OPTIONS` `--max-old-space-size` (64, 128, 256) and `--max-semi-space-size=1` | none. The binary is Bun, not Node. |
| `CLAUDE_CODE_SAFE_MODE=1` (no plugins, hooks, MCP, skills) | about -5 MB. The plugins cost almost nothing. |
| `CLAUDE_CODE_NO_FLICKER=1` | none or slightly worse on a new idle pane. A long conversation is not tested. The docs claim the effect is there. |

The Claude Code docs have no setting for the heap size and no memory figure for a session. The only RAM figure is "4 GB+" in the system requirements.

## Against the research note

The note lists these items as UNVERIFIED. This handoff measured them:

- Claude Code 2.1.332 holds about 275 MB in a new pane in this image under gVisor.
- The idle growth of 400 to 500 MB per minute from the issue reports did not appear. The pane stayed flat for 90 s.
- Bun ignores the Node heap flag. This agrees with the note.

Not measured: the note's lever 5 (`QWEN_CODE_NO_RELAUNCH=1`), the language servers, the Herdr scrollback and `CLAUDE_CODE_TOOL_MEMORY_LIMIT`.

## What to do to save memory

1. Close the Claude panes you do not use. Each one frees about 275 MB or more. `claude -r` brings a session back.
2. Restart or `/compact` a long session. A long session is about 130 MB above a new one.
3. Close idle shell panes. Each one frees about 20 MB.
4. Raise `mem_limit` again if you need more panes. PR #429 set 4 GB. A higher limit adds room and does not reduce use.

## Node in the image

Node is not running, so it costs no RAM. Removing it saves only disk, and it breaks tools:

- `qwen-code` (296 MB) is an npm package and needs Node.
- `yaml-language-server`, `bash-language-server` and `vscode-langservers-extracted` (51 MB in all) use the `npm:` backend of mise.
- Node itself is 136 MB.

Claude Code does not need Node. Recommendation: keep Node.

## TokenEconomizer

The python process `toolprune apply-pending` is not stuck. The plugin starts it on purpose. It waits until every session of the repo is quiet, for at most 24 hours (`PENDING_MAX_S` in `fold.py`). The plugin is healthy: 101 sessions folded, 0 overhead, one old "Not logged in" error from 2026-11-28 (the judge call). The installed copy equals the source in `/home/agent/token-economizer`.

## Open decision (ask the owner)

The setting `toolprune=auto` holds a deny list of 47 tools that the plugin saw no use for in 88 sessions. It includes GitHub MCP tools that the PR steps use: `create_branch`, `push_files`, `pull_request_read`, `issue_write`. The plugin writes the list when the repo is quiet, and at the latest at 2026-11-30 08:15 UTC. A denied tool is missing from new sessions until `te toolprune restore`.

The owner did not decide. The options:

1. Set `toolprune` to manual. The plugin writes nothing until `te toolprune apply`. The waiter then exits. This is the recommendation.
2. Keep `auto` and protect the GitHub tools with `toolprune_protect`.
3. Keep `auto` as it is.

## Traps

- The agent shell has no `CLAUDE_CODE_OAUTH_TOKEN`. `claude -p` in a test then prints "Not logged in". `compose.yaml` sets the proxy placeholder for it. Use that placeholder for a test run. It is not a secret.
- Unset the `CLAUDE_CODE_*` session variables of the parent for a test run, so the child is not a child session.
- The scratchpad is `noexec`. Run a script with `bash <file>`.
- gVisor has no `RssAnon` and no `smaps_rollup`. `smaps` `Anonymous` counts about 15% more than `AnonPages` in `/proc/meminfo`. Use `free -m` "used" as the total.
- The test scripts were in the scratchpad. They are not in the repo.

## Not tested

- The cost of a subagent or a fork against a new pane. They share one process, so they are likely cheaper.
- How a session grows over a long run.
- The short peak of memory when a TokenEconomizer hook runs for each tool call (0.30 s for each call).
- The config location of the MCP servers (drawio, flux, github). No Claude process has a child process, so none runs locally.

## Next steps

1. The owner decides the `toolprune` setting before 2026-11-30 08:15 UTC.
2. The owner closes the Claude panes in use that are not needed.
3. Optional: measure a subagent against a new pane, if the owner wants parallel work in one session.
