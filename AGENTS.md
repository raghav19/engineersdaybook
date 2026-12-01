# Agents

Behavioral guidelines to reduce common LLM coding mistakes. Merge with project-specific instructions as needed.

**Tradeoff:** These guidelines bias toward caution over speed. For trivial tasks, use judgment.

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.
- If another approach may work better and nobody tested it, leave a `TODO:` comment on the line you wrote. Name the approach and the check that validates it.

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:
- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:
- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.

## 5. Secrets

**Never commit secrets to the repository. Reference secrets by name, never by literal value.**

- Reference secrets by name (env var, e.g. $GH_TOKEN), never by literal value.
- Never echo, cat, print, or paste a secret's raw value into output or context — including config files, .env, or CLI auth files that may contain one.
- Auth is set up outside the session (`gh auth login`, etc.) before work starts; the agent calls tools (`gh`, `git`) that use stored credentials implicitly.
- If a command's output contains a credential, redact it before showing it (write `<REDACTED>` in place of the value).
- If a secret is genuinely missing, stop and ask — don't request the value be pasted into chat.

## 6. Agent skills

### Issue tracker

Issues and specs live as GitHub issues on `raghav19/engineersdaybook`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

In the agent sandbox (`.devcontainer/README.md`), `GH_TOKEN` is a placeholder that the proxy replaces, so `git push` and the GitHub MCP tools work there as on the host. The sandbox has no `gh`.

### Triage labels

Default five canonical roles, label strings equal to their names (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Per-project, not root-level: each `code/<project>/` is an independent project with its own `CONTEXT.md` and `docs/adr/`. See `docs/agents/domain.md`.

### Kubernetes and Flux schemas

Before you write or edit a Kubernetes, Flux, Gateway API or other CRD manifest, read `docs/agents/kubernetes.md` in full.

## 7. Host handoff

Never push to `main`. Before you ask the user to run a command on the host, read `docs/agents/host-handoff.md` in full.

## 7a. Pull requests

Before you commit, push, or create or update a pull request, read `docs/agents/pull-requests.md` in full. Follow its steps in order.

## 8. Sandbox network

The agent sandbox sits on an internal Docker network, and its only way out is the proxy. It reaches only the hosts listed in `.devcontainer/policy/agent.yaml` and `.devcontainer/policy/builder.yaml`. On a `403`, a tunnel error or a TLS error for a public host, stop and ask the user to approve the host. Read `docs/agents/sandbox-network.md` in full first.

## 9. Diagrams

Draw a flow or a system as a diagram, and keep the text short. Use a Mermaid `sequenceDiagram` for a flow over time. Use draw.io for the picture of a system.

Before you create or edit a diagram, read `docs/agents/diagrams.md` in full.

## 10. Python

Before you write or edit Python, read `docs/agents/python.md` in full.

## 11. Git worktree workflow

Always use git worktrees for agent work. Use Herdr's worktree commands to create and manage worktrees.

**Use Herdr, not raw git commands:**
- Create: `herdr worktree create --branch <branch> --label <slug>`
- List: `herdr worktree list`
- Remove: `herdr worktree remove`

**Why Herdr?**
- Herdr tracks worktree state and integrates with the editor (TTT)
- prefix+t opens TTT in the active worktree
- Herdr manages the worktree lifecycle (creation, switching, cleanup)

**Agent workflow:**
1. User creates worktree via Herdr (or asks agent to run `herdr worktree create`)
2. Agent works in the worktree directory (Herdr provides the path)
3. When done, commit and push from the worktree
4. User removes worktree via Herdr when work is complete

## 12. Sandbox image

Before you add or remove tools or LSP servers in `.devcontainer/agent/`, read `.devcontainer/AGENTS.md` in full.

## 13. Simplified Technical English

All text you produce — plans, explanations, PR bodies, commit messages, comments, error strings, log messages, docstrings — must follow ASD-STE100 structural rules. Before you finish any change, invoke `/asd-ste100` for the rule set and worked examples.

## 14. Project docs

Before you write or edit a topic doc in the `docs/` folder of a project, read `docs/agents/project-docs.md` in full.

## 15. Documents for agents

Before you create or edit a document that an agent reads, invoke `/writing-for-agents`. These documents are skills, `AGENTS.md`, the files in `docs/agents/`, and any doc that `AGENTS.md` points to.

## 16. Code comments

Write each comment as a one-line signpost. It gives a reason, a trap or a link. The code gives the rest.

- Lead with the effect in plain words. Example: `# Blocks calls to the internet.` Put a trade-off on its own line. In a chain of commands, comment only what a reader cannot guess.
- Keep a comment that states a reason, a trap or a coupling to another file. Example: `# Must equal the port in config/server.yaml.` Delete a comment that repeats the next line.
- Link to the upstream docs when they explain the topic. Use one link for each topic, at its first use in the file. Check that each URL returns 200.
- Link to a README anchor in place of a flow. Example: `# Flow: README.md#run-flow`.
- Limit a file header to two lines: what the file is, and one link.
- Describe the end state. Write no measurement, date, test result or history.
- Update the comment of each line that you change. A stale comment is a defect.
- After a comment-only change with `#` comments, this command prints nothing: `git diff -U0 | grep -E '^[+-][^+-]' | grep -vE '^[+-]\s*(#|$)'`

## 17. Research notes

Before you research a topic, read `docs/agents/research-wiki.md` in full. Read it also after you add or edit a note in `docs/research/`. Read it also when the user asks you to lint the notes.

---

**These guidelines are working if:** fewer unnecessary changes in diffs, fewer rewrites due to overcomplication, and clarifying questions come before implementation rather than after mistakes.
