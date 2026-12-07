# Herdr with agents in nono

Question: is the `sh` parent with `HERDR_AGENT` the correct way to run Herdr with nono, and what else does it need?
Research date: 2026-12-07. Herdr 0.9.5, nono 0.83.0.
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): the measurements of the setup.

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

Three changes can make the setup stronger. I did not make them.

1. End the `sh -c` text of each alias with `; exit $?`. `dash` keeps `sh` as the parent today. A shell that runs its last command with `exec` would break the detection. [inference]
2. Remove `$HOME/.config/herdr` from `read` in the profile. The folder holds session snapshots and logs. Check first that Claude and its plugins still start. [inference]
3. Set `resume_agents_on_restore = false` in `configs/herdr-config.toml`. [inference]

## Not checked

- Detection of Qwen Code in Herdr.
- Resume of a session after a server restart.
