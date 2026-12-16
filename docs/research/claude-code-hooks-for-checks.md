# Claude Code hooks that run the repo checks in the sandbox

Question: How can Claude Code run the prek checks before the agent ends its turn? How can it ask the user before a command skips a git hook? The hooks must work with `allowManagedHooksOnly: true` in the sandbox.

Source: read on 2026-12-12 through a docs agent (WebFetch summaries, not the raw pages). The Claude Code hooks reference https://code.claude.com/docs/en/hooks, the settings reference https://code.claude.com/docs/en/settings-reference.md and https://code.claude.com/docs/en/settings. A test of the two hook scripts in the agent sandbox.
Related: [agent-harness-controls](agent-harness-controls.md): more Claude Code hook events (`SubagentStop`, `PostToolUse`, `SessionStart`) and other controls, ranked.
Related: [long-running-agent-handoff](long-running-agent-handoff.md): `PreCompact` exit 2 blocks a compaction, `SessionStart` has a `compact` matcher, and only the status line gets the context usage. A loop design that uses the Stop hook to end a session before compaction.

Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): hooks are child processes of Claude, so they run in nono.
Related: [terminal-mermaid-rendering](terminal-mermaid-rendering.md): a force-enabled plugin is exempt from `allowManagedHooksOnly`.
Related: [kubernetes-manifest-harness](kubernetes-manifest-harness.md): adds `async` and `asyncRewake` from the raw hooks page of 2026-12-15. An `asyncRewake` hook wakes Claude on exit code 2, Claude Code enforces its `timeout`, and an async hook cannot block.
Related: [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): a `PreToolUse` hook with the shape of `ask-before-skip.sh` is the local equivalent of the tfctl delete gate.
Related: [github-ci-result-for-agent-hook](github-ci-result-for-agent-hook.md): adds the GitHub API calls for the CI result and the job log of a PR, and the `timeout` of an `asyncRewake` hook (no documented upper limit).

Evidence tags: **[primary]** means a WebFetch summary of the Claude Code docs. Check the exact words on the page before you quote them. **[spike]** means a test in the agent sandbox on 2026-12-12. **[repo]** means a file in this repo.

## Answer

1. **Put the hooks in the managed settings.** `allowManagedHooksOnly` blocks the user, project and local hooks. Only the managed hooks and the hooks of force-enabled plugins run. A hook in the project `.claude/settings.json` does not run in the sandbox.
2. **A Stop hook that exits 2 blocks the stop.** Claude gets stderr as the reason and keeps working.
3. **Use `stop_hook_active` as the loop guard.** The 8-block cap resets at each tool call. So a failure that Claude cannot fix can loop when Claude keeps calling tools.
4. **A PreToolUse hook can make Claude Code ask the user.** It prints `permissionDecision: "ask"`. This is a text match on the command, not a security boundary.

## Stop hook

| Claim | Source |
|---|---|
| Stop hooks get the common fields (`session_id`, `transcript_path`, `cwd`, `permission_mode`, `hook_event_name`) and `stop_hook_active`, `last_assistant_message`, `background_tasks`, `session_crons`. | [primary] hooks, "Stop" |
| `stop_hook_active` is `true` when Claude Code already continues because of a stop hook. | [primary] hooks, "Stop" |
| Exit 0: the action goes ahead. Exit 2: on an event that can block, Claude Code stops the action. Another code is a non-blocking error. | [primary] hooks, "Exit code output" |
| For Stop, exit 2 prevents Claude from stopping and continues the conversation. | [primary] hooks, exit code 2 table |
| JSON alternative: `decision: "block"` with a required `reason`. | [primary] hooks, "Stop" |
| After 8 continuations in a row, Claude Code ends the turn. Each tool call resets the count. `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP` changes the cap. | [primary] hooks, "Stop" |
| A hook runs in the current directory with the environment of Claude Code. `CLAUDE_PROJECT_DIR` stays at the start folder when Claude enters a worktree during the session. So read `cwd` from the input. | [primary] hooks, command hooks |

## PreToolUse hook

| Claim | Source |
|---|---|
| The Bash command is in `tool_input.command`. | [primary] hooks, PreToolUse input |
| `{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "ask", "permissionDecisionReason": "..."}}` makes Claude Code ask the user. | [primary] hooks, "PreToolUse decision control" |
| The deny and ask rules still apply, whatever the hook returns. With many hooks, `deny` > `defer` > `ask` > `allow`. | [primary] hooks, "PreToolUse decision control" |

## Settings

| Claim | Source |
|---|---|
| `allowManagedHooksOnly` blocks user, project, local and plugin hooks, and hooks in agent frontmatter. Hooks from plugins in the managed `enabledPlugins` are exempt. | [primary] settings-reference, "What runs under allowManagedHooksOnly" |
| Claude Code watches the settings files and applies edits to `hooks` without a restart. | [primary] settings, "When edits take effect" |
| `compose.yaml` mounts `configs/managed-settings.json` as one file. A host checkout can replace the file, and a file mount keeps the old one. So a change needs a sandbox restart. | [repo] `.devcontainer/compose.yaml`, `.devcontainer/README.md` |

## Spike

| Case | Result |
|---|---|
| Stop hook, changed files pass prek | exit 0 [spike] |
| Stop hook, a new script with a shellcheck finding, `cwd` in a subfolder | exit 2, prek output on stderr [spike] |
| Stop hook, `stop_hook_active: true` | exit 0 [spike] |
| Stop hook, `cwd` not in a git repo | exit 0 [spike] |
| PreToolUse hook, `SKIP=…` or `--no-verify` | prints `"ask"` [spike] |
| PreToolUse hook, plain `git commit` | no output, exit 0 [spike] |
| prek with a deleted file in `--files` | warns and ignores the file [spike] |

## Open questions

- A live run of both hooks in a Claude Code session. The spike fed JSON to the scripts by hand.
- Does stderr of a non-blocking error reach the user? The docs summary did not say.
