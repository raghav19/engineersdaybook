# Long-running agent work: stop before compaction, then hand off

Question: How can long-running agent work run as a deterministic loop? Before a session compacts, the work stops, a handoff doc records the state, and a new agent with a fresh context window continues. Which Claude Code settings, hooks and CLI modes support this loop? What does Anthropic recommend for long-running agents?

Source: read on 2026-12-14. The Claude Code docs as raw Markdown, through `curl`: https://code.claude.com/docs/en/model-config.md , https://code.claude.com/docs/en/settings-reference.md , https://code.claude.com/docs/en/env-vars.md , https://code.claude.com/docs/en/context-window.md , https://code.claude.com/docs/en/hooks.md , https://code.claude.com/docs/en/hooks-guide.md , https://code.claude.com/docs/en/statusline.md , https://code.claude.com/docs/en/headless.md , https://code.claude.com/docs/en/sessions.md , https://code.claude.com/docs/en/cli-reference.md , https://code.claude.com/docs/en/agent-sdk/sessions.md , https://code.claude.com/docs/en/best-practices.md . Claude Code 2.1.341 is in the agent sandbox.
Related: [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md): the Stop hook facts (exit 2, `stop_hook_active`, the 8-block cap). This note does not read them again.
Related: [agent-harness-controls](agent-harness-controls.md): `SessionStart` facts (only `command` and `mcp_tool` hooks, plain stdout goes into the context). This note adds the `compact` source.

Evidence tags: **[primary]** means the raw Markdown page of the docs, read on 2026-12-14. The text in quotes is word for word. **[measured]** means a command in the agent sandbox. **[inference]** means my conclusion from the facts. **[not checked]** means that I could not read the source.

## Answer

1. **Auto-compaction triggers at the auto-compact window.** On current 1M models the default window is `auto`, 400K. Compaction runs at about 367K tokens. Turn it off with the setting `autoCompactEnabled: false` or the variable `DISABLE_AUTO_COMPACT=1`. Change the threshold with `autoCompactWindow`, `--autocompact`, `CLAUDE_CODE_AUTO_COMPACT_WINDOW` or `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`.
2. **`PreCompact` can block a compaction.** Exit 2 or `"decision": "block"` blocks it. Its input has `trigger` (`manual` or `auto`) and `custom_instructions`. Its stdout goes to the compaction summary as instructions. It does not go to the main model as a message, and Claude Code discards `systemMessage`.
3. **`SessionStart` has a `compact` matcher.** Claude Code runs it after a compaction and adds its stdout to the compacted context.
4. **Only the status line gets the context usage.** The field is `context_window.used_percentage`. No hook input has a context usage field. Only `SessionStart` on `resume` or `fork` gets `context_tokens`.
5. **A plain `claude -p` starts a fresh conversation.** It loads CLAUDE.md, hooks, skills and settings again. `--continue` and `--resume` load the old conversation, with its last compaction summary. The Agent SDK has the same `continue`, `resume` and `fork` options. The SDK docs say that a fresh session with the results in its prompt "is often more robust" than a resume.
6. **The two Anthropic engineering posts: not checked.** The proxy blocked `www.anthropic.com` with `403`. The Claude Code best practices page says: write `SPEC.md`, then "start a fresh session to build from it".

Result [inference]: a deterministic loop is possible with parts that exist. Set the auto-compact window, block `auto` compaction with a `PreCompact` hook, and stop each session from a hook or a status line value. An outer script then starts a new `claude -p` with the handoff doc in the prompt. The section "Loop design" gives the details.

## 1. When auto-compaction triggers

| Claim | Source |
|---|---|
| "The auto-compact window is how full the context window can get before Claude Code compacts the conversation." | [primary] model-config, "Context window and auto-compaction" |
| With no window set, "Claude Code compacts when the conversation reaches the model's context limit", with exceptions. Sonnet 4.6 and Opus 4.6 without extended context compact at 200K. Current native 1M models (Fable, Sonnet 5 and later, Haiku 5.5, Opus 4.7 and later) compact near 400K. | [primary] model-config, "Default auto-compact thresholds" |
| "On `auto` at 400K, compaction runs at about 367K tokens." With `/autocompact 1M`, "compaction runs at about 967K tokens". | [primary] model-config, "Compaction near 400K on a 1M model" |
| The window can be larger than 400K. Case 1: each request sends more than about 180K tokens of system prompt, tools and instruction files. Case 2: a resume of a conversation past 400K ("1M until the conversation compacts"). Case 3: scheduled tasks. Case 4: Claude Code before v2.1.334. | [primary] model-config, "Sessions that run past 400K by default" |
| `claude -p` and Agent SDK sessions with no window set use `auto` too. | [primary] headless, "Change when a session compacts" |
| Idle compaction also compacts a conversation after about one hour idle, at 200,000 tokens or more by default. It is on by default only in interactive terminal, VS Code and Desktop sessions. `idleCompaction: false` turns it off. | [primary] settings-reference, "`idleCompaction`" |

Keys to turn off or change compaction:

| Key | Kind | What it does | Source |
|---|---|---|---|
| `autoCompactEnabled` | setting, any file, default `true` | `false`: "Claude Code doesn't compact automatically". | [primary] settings-reference, "`autoCompactEnabled`" |
| `DISABLE_AUTO_COMPACT` | env var | `1` turns off auto-compaction and idle compaction. "The manual `/compact` command remains available." It overrides `autoCompactEnabled`. | [primary] env-vars |
| `DISABLE_COMPACT` | env var | `1` turns off "all compaction, including `/compact`". | [primary] env-vars |
| `autoCompactWindow` | setting, at least `100000` tokens | Sets the window for every model. Capped at the context window of the model. | [primary] settings-reference, "`autoCompactWindow`" |
| `modelSettings.<model>.autoCompactWindow` | setting | The window for one model. `/autocompact <size>` writes it. | [primary] model-config, "Set the auto-compact window" |
| `--autocompact` | CLI flag | The window for one run. It overrides all settings scopes, managed settings too. | [primary] model-config, "Set the auto-compact window" |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | env var, `100000` or more | Takes precedence over the command, the flag and the setting. | [primary] model-config, "Set the auto-compact window", and env-vars |
| `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` | env var, 1 to 100 | "Set the percentage (1-100) of the auto-compact window at which auto-compaction triggers." Applies to subagents too. | [primary] env-vars |

## 2. The `PreCompact` hook

| Claim | Source |
|---|---|
| Matcher `manual` fires on `/compact`. Matcher `auto` fires on auto-compact at the window and on idle compaction. | [primary] hooks, "PreCompact" |
| Input: the common fields (`session_id`, `transcript_path`, `cwd`, `hook_event_name` and others) plus `trigger` and `custom_instructions`. For `auto`, `custom_instructions` is `null`. | [primary] hooks, "PreCompact input" |
| "Exit with code 2 to block compaction." "You can also block by returning JSON with `"decision": "block"`." | [primary] hooks, "PreCompact" |
| "If compaction was triggered proactively before the context limit, Claude Code skips it and the conversation continues uncompacted. If compaction was triggered to recover from a context-limit error already returned by the API, the underlying error surfaces and the current request fails." | [primary] hooks, "PreCompact" |
| "Claude Code discards a PreCompact hook's `systemMessage` and `continue` fields." | [primary] hooks, "PreCompact" |
| "When a PreCompact hook exits 0 and doesn't block, Claude Code uses its stdout as instructions for the compaction summary." Limit: 10,000 characters for each hook. | [primary] hooks, "PreCompact output" |
| For a manual `/compact`, the stderr of exit 2 "is shown to the user". | [primary] hooks, "PreCompact" |
| `PostCompact` gets `trigger` and `compact_summary`, and "has no decision control". | [primary] hooks, "PostCompact" |

Result [inference]: `PreCompact` has no channel to the main model. Its stdout goes only to the summary step. A block does not tell the model to stop. A block only delays the compaction until the context limit, and then the request fails. So the hook alone does not write a handoff. Another part must stop the session before the limit (see "Loop design").

## 3. The `SessionStart` hook after a compaction

| Claim | Source |
|---|---|
| Matcher `compact`: "Auto or manual compaction". The input field `source` is `"compact"` after compaction. | [primary] hooks, "SessionStart" and "SessionStart input" |
| After compaction, Claude Code runs the `SessionStart` hooks that match `compact` "and adds their output to the compacted context". | [primary] context-window, "What survives compaction" |
| "Use a `SessionStart` hook with a `compact` matcher to re-inject critical context after every compaction." Plain stdout goes into the context of Claude. | [primary] hooks-guide, "Re-inject context after compaction" |
| `additionalContext` in `hookSpecificOutput` adds a string to the context. | [primary] hooks, "SessionStart decision control" |
| After compaction, Claude Code reloads the project-root CLAUDE.md, auto memory and the plan from disk. Up to five recently changed files come back. Claude Code summarizes "Context that hooks added earlier" with the rest of the conversation. | [primary] context-window, "What survives compaction" |

## 4. Context usage for a hook or the status line

| Claim | Source |
|---|---|
| The status line gets `context_window.total_input_tokens`, `context_window.context_window_size`, `context_window.used_percentage`, `context_window.remaining_percentage` and `context_window.current_usage`. | [primary] statusline, "Available data" |
| "In a local session, `used_percentage` is `total_input_tokens` as a percentage of your auto-compact window, or of `context_window_size` when auto-compact is off." Before v2.1.336 it was a percentage of `context_window_size`. | [primary] statusline, "Context window fields" |
| `used_percentage` "may be `null` early in the session". `current_usage` is `null` or zeros after `/compact` until the next API call. | [primary] statusline, "Available data" and "Context window fields" |
| The status line script runs when a new assistant message arrives, after `/compact`, and on a `refreshInterval` timer, with a 300 ms debounce. It gets `session_id` and `transcript_path`. | [primary] statusline, "When the status line updates" and "Available data" |
| The common hook input fields have no token or context usage field. | [primary] hooks, "Common input fields" |
| `SessionStart` with `source` `resume` or `fork` gets `context_tokens`: "Tokens the first request of the resumed session re-sends as its prompt". | [primary] hooks, "SessionStart input" |
| `/context` shows the live usage to the user. | [primary] context-window, "Check your own session" |
| The status line runs only in an interactive session. | [not checked] The statusline page does not say if `-p` runs it. |

Result [inference]: a hook can get the usage in two ways. (a) The status line script writes `used_percentage` to a file with the `session_id` in its name, and a `Stop` or `PreToolUse` hook reads the file. (b) The hook reads the `usage` of the last assistant message in `transcript_path`. The docs say the transcript "may lag the in-memory conversation". Path (b) does not depend on the status line, so it works in `-p`.

## 5. Headless continuation

| Mode | What it keeps | What starts fresh | Source |
|---|---|---|---|
| `claude -p "<prompt>"` | Settings, hooks, skills, subagents, MCP servers, auto memory and CLAUDE.md: "`claude -p` discovers and loads them as an interactive session would". | A new conversation and session ID. `SessionStart` fires with `startup` [inference from hooks, "SessionStart"]. | [primary] headless, "Start faster with bare mode" |
| `claude -p --continue` | The most recent conversation in the directory. With `-p`, it includes `-p`, SDK and `/loop` sessions. | Flags such as `--mcp-config`, `--settings`, `--allowedTools` are not restored. Pass them again. | [primary] headless, "Continue conversations", and sessions, "`/loop`, `-p`, Agent SDK, and background sessions" and "Flags to pass again when you resume" |
| `claude -p --resume <id>` | The conversation of that session ID (or `.jsonl` path). "If the session was compacted, Claude continues with the last compaction's summary, the messages that compaction left unsummarized, and every message since." The model, and an active goal. | Background Bash and monitor tasks "aren't restored". | [primary] sessions, "What a resumed session restores" |
| `--fork-session` with `--resume` | A copy of the history in a new session. | A new session ID. | [primary] hooks, "SessionStart" matcher `fork` |
| `--no-session-persistence` | Nothing on disk. "sessions are not saved to disk and cannot be resumed". Print mode only. | All. | [primary] cli-reference |
| Agent SDK `query()` | One call takes as many turns as it needs. | Each call with no `continue` or `resume` is a new session [inference]. | [primary] agent-sdk/sessions, "Choose an approach" |
| SDK `continue_conversation=True` / `continue: true`, `resume`, `fork` | Continue: the most recent session in the directory. Resume: a session ID. Fork: "a new session that starts with a copy of the original's history". "Sessions persist the conversation, not the filesystem." | Fork leaves the original unchanged. | [primary] agent-sdk/sessions, "Continue, resume, and fork" |

| Claim | Source |
|---|---|
| "Don't rely on session resume. Capture the results you need (analysis output, decisions, file diffs) as application state and pass them into a fresh session's prompt. This is often more robust than shipping transcript files around." | [primary] agent-sdk/sessions, "Resume across hosts" |
| `--max-turns` and `--max-budget-usd` limit a print-mode run. | [primary] cli-reference |
| `SessionStart` output `initialUserMessage` is "used as the first user message in non-interactive mode with the `-p` flag and in Agent SDK". | [primary] hooks, "SessionStart decision control" |

## 6. Anthropic guidance on long-running agents

| Claim | Source |
|---|---|
| "Effective harnesses for long-running agents": the recommended pattern (fresh sessions, a progress file, a feature list, git commits). | [not checked] https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents . The proxy returned `403` for `www.anthropic.com` [measured]. |
| "Effective context engineering for AI agents": the recommended pattern (compaction, structured notes, subagents). | [not checked] https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents . Same `403`. |
| "Once `SPEC.md` exists, start a fresh session to build from it, so the build begins with a clean context and a written definition of done." | [primary] best-practices, "Brainstorm with Claude first" |
| `/goal` "matters for long background runs, where Claude sometimes ends a turn with a progress summary while items are still open, and the goal sends it back." | [primary] best-practices, "Give Claude a check to run" |
| "If you don't need the history at all, a fresh session still costs less." | [primary] best-practices, "Keep cost and context down" |
| `/clear` plus one new prompt "works better almost every time" than a third correction. | [primary] best-practices, "Steer the session" |

To read the two posts, the user must approve `www.anthropic.com` for research. See `docs/agents/sandbox-network.md`.

## Loop design [inference]

All steps below are my conclusions from the facts above. I tested none of them.

1. Set a known threshold. Use `autoCompactWindow` (or `CLAUDE_CODE_AUTO_COMPACT_WINDOW`) in the loop, so the stop point does not change with the model or the 400K rule.
2. Stop the session before the threshold. A `Stop` hook or `PreToolUse` hook reads the usage (section 4, path a or b). Above a limit, for example 70% of the window, the `Stop` hook exits 2 with the reason "write the handoff doc, commit, and end". The 8-block cap and `stop_hook_active` apply (see [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md)).
3. Block `auto` compaction as a backstop. A `PreCompact` hook with matcher `auto` exits 2. Then a missed stop ends in a failed request, not in a silent summary. Keep `manual` open for the user.
4. Run an outer loop. A script runs `claude -p` with no `--continue`, with a prompt that names the tracking issue and the handoff doc. Each run gets a fresh context window and the same hooks and CLAUDE.md. The script stops when the handoff says "done", or when a run hits its limit (`--max-turns`, `--max-budget-usd`).
5. Keep a `SessionStart` hook with matcher `compact` as a fallback. If a compaction occurs, it injects the path of the handoff doc and the issue number.

Open points: test that `PreCompact` exit 2 blocks `auto` compaction in `-p`. Test the `Stop` hook stop at a set percentage. Read the two Anthropic posts.
