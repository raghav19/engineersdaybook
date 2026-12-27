# Agents

This file holds the workflow. The rules are in the checks: `prek.toml` in the root and in each project. A rule that no check covers is here, or in the `AGENTS.md` of its project.

## The loop

1. Make a worktree: `git worktree add -b <branch> ../engineersdaybook.worktrees/<slug> origin/main`. Tell the user its path.
2. Commit. → done: each prek hook passes. When a check fails, fix the cause, and keep the check as strict as it was.
3. Merge `origin/main`, push, and open the PR with `mcp__github__create_pull_request` and the `pr` skill. Ask the user about a conflict that is not clear.
4. Read CI with `mcp__github__pull_request_read`. → done: each check run is `success`.
5. The user reviews and merges. Answer each review thread.

Make a new rule a hook, and prove that it fails on a bad sample. Write prose only when no hook can check the rule.

## Principles

- When a request is unclear, list each reading and ask the user to choose.
- Say so when a simpler approach exists. Write the minimum code.
- Leave unrelated code unchanged. Report dead code to the user.
- Fix a bug from a failing test.
- When an untested approach may work better, leave a `TODO:` with the approach and the check that proves it.

## Secrets

- The repo, its PRs and its CI logs are public. Name a secret (`$GH_TOKEN`), and write `<REDACTED>` for its value.
- If a secret is missing, stop. Ask the user to supply it outside the chat.
- For an AWS account ID, always write the dummy `123456789012`.

## Always

- Write all text with `/asd-ste100`, also PR bodies.
- The sandbox has no `gh` and no `herdr`.
- A command for the user runs on the host, which sees only pushed commits. Push first, then give the branch, the commit and the command.

## Docs to read

| When you | Read |
|---|---|
| start, continue or hand off work, or write an ADR, a `design.md` or a `spec.yaml` | `docs/agents/delivery-flow.md` |
| research an outside tool or topic, or edit `docs/research/` | `docs/agents/research-wiki.md` |
| work in `.devcontainer/` or in a project under `code/` | its `AGENTS.md` and `CONTEXT.md`, if they exist |
| get a `403`, a tunnel error or a TLS error in the sandbox | `docs/agents/sandbox-network.md` |
| draw a diagram | `docs/agents/diagrams.md` |
| write Python, or a test that a hook runs | `docs/agents/python.md` |
| write a code comment | `docs/agents/code-comments.md` |
| write a topic doc in the `docs/` folder of a project | `docs/agents/project-docs.md` |
| write a README, a skill, or a doc for agents | the skill `/writing-for-agents` |

## Agent skills

- **Issue tracker:** GitHub issues of `raghav19/engineersdaybook`. See `docs/agents/issue-tracker.md`. In the sandbox, do its `gh` steps with the GitHub MCP tools.
- **Triage labels:** the five defaults. See `docs/agents/triage-labels.md`.
- **Domain docs:** in each `code/<project>/`, not in the root. See `docs/agents/domain.md`.
