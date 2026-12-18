# Herdr with agents in nono

Question: is the `sh` parent with `HERDR_AGENT` the correct way to run Herdr with nono, and what else does it need?
Research date: 2026-12-07. Herdr 0.9.5, nono 0.83.0.
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): the measurements of the setup.
Related: [vscode-git-worktrees](vscode-git-worktrees.md): the agent worktrees moved from `~/.herdr/worktrees/` to `~/engineersdaybook.worktrees/`.
Related: [herdr-worktrees](herdr-worktrees.md): how a worktree shows in the Herdr sidebar, and the `[worktrees] directory` setting.

## Answer

The setup is correct, but it is a workaround. Neither project documents a method for nono on Linux. nono has an open issue for it.

## Facts

- Herdr: "Set `HERDR_AGENT=<agent>` on the wrapper command". The hint applies only to the foreground process, and the page says not to export it globally. The only nono example is for macOS. [doc] https://github.com/herdrdev/herdr/blob/v0.9.5/docs/next/website/src/content/docs/agents.mdx
- On Linux, the hint on nono itself fails, because Herdr cannot read the environment of the nono supervisor. The reporter uses a `sh` parent that ends with `; exit $?`. The issue is open. [issue] https://github.com/nolabs-ai/nono/issues/2107
- A comment on another open issue starts nono with `exec -a claude`, so the process has the name of the agent. Not tested here. [issue] https://github.com/nolabs-ai/nono/issues/1600
- The same issue reports a Codex start that stalls in a Herdr pane with nono 0.71. The test here did not see a stall with Claude. [issue] [measured]
- Any process that reaches `herdr.sock` has the full API: it can start processes and type into panes. Herdr has no check of the caller. [issue] https://github.com/herdrdev/herdr/issues/481 and https://github.com/herdrdev/herdr/issues/3727
- With `configs/nono-agent.json`, a connect to a Herdr socket from nono gets `Permission denied`. Your shell connects. The test used a named session under `~/.config/herdr/`. [measured]
- After a server restart, Herdr resumes a Claude session with `claude --resume <id>`. This needs the Claude integration. The key `[session] resume_agents_on_restore = false` turns it off. The docs do not say if a shell runs the command, so an alias may not apply. [doc] https://github.com/herdrdev/herdr/blob/v0.9.5/docs/next/website/src/content/docs/session-state.mdx
- The integration is not installed in the sandbox. [measured]
- The nono docs have no page about Herdr. For Claude they use the signed registry profile `nolabs-ai/claude`, and they say to extend it for local needs. [doc] https://nono.sh/docs/cli/clients/claude

## Effect on the sandbox

The branch `sandbox-herdr-nono` makes three changes:

1. Each `sh -c` text of an alias ends with `; exit $?`. `dash` keeps `sh` as the parent today. A shell that runs its last command with `exec` would break the detection. [inference]
2. The profile no longer grants `read` on `$HOME/.config/herdr`.
3. `configs/herdr-config.toml` sets `resume_agents_on_restore = false`.

Without the socket, an agent in nono cannot run a `herdr` command that talks to the server, for example `herdr worktree create`. `git worktree add` under `~/.herdr/worktrees/` works. [measured] `AGENTS.md` still names the `herdr` command.

## Test of the changes

A throwaway agent next to the live one, with its own home, on `runc`. [measured]

- The process tree is `bash`, `sh`, `nono`, `claude`. `herdr agent start` reached `idle` in 3.8 s. A prompt showed `working`, then `idle`.
- In nono, `~/.config/herdr`, `session.json` and `herdr.sock` give `Permission denied`.
- Claude, `claude -p` and the 4 MCP servers work without the `~/.config/herdr` grant.
- The exit code and the arguments pass through `sh`.
- Herdr detects Qwen Code and shows `idle`.
- `herdr config check` accepts the config.

## Not checked

- The effect of `resume_agents_on_restore` after a server restart.
- A Qwen Code prompt in Herdr.
- On a new home, one run of `e2e.sh` section J stayed `idle` after the prompt. The cause is not known.
