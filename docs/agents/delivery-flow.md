# Delivery flow

Each piece of work in a project under `code/` goes through these three phases, in order. Each phase can have more than one pull request. The tracking issue lists all of them in merge order (see "Tracking issue"). Start a phase only after each pull request of the phase before it merges.

| Phase | The agent does | Output | Pull request | Check |
|---|---|---|---|---|
| 1. Design | Works in plan mode with the owner. | `code/<project>/docs/design.md` | Design only | Owner review |
| 2. Decision | Writes the ADR with the skill `domain-modeling`, in `code/<project>/docs/adr/`. Writes `spec.yaml` from the ADR, as `docs/agents/specs.md` says. | ADR and spec | ADR and spec together | The owner reviews each spec entry against its ADR |
| 3. Build | Writes the code from the spec, as the `AGENTS.md` of the project says. | Code and tests | Code only | The hooks, CI, and the owner review of the plan |

The part of the agent ends when the last pull request of phase 3 merges. The `AGENTS.md` of the project tells how the change goes live and how to check it.

## Tracking issue

1. At the start of a piece of work, create one tracking issue with the GitHub MCP tool `mcp__github__issue_write`. The sandbox has no `gh`, so use the MCP tool for each step of `docs/agents/issue-tracker.md`.
2. In the issue body, list the pull requests in merge order as a task list. Example: issue #700.
3. Open many small pull requests, not one large pull request. Follow `docs/agents/pull-requests.md` for each one.
4. Start each PR body with `Part of #<issue>` and the place of the PR in the merge order. In the last PR body, write `Closes #<issue>`.

## Merge order

Create each branch from `origin/main`. When a PR needs the change of an earlier PR, create its branch after the earlier PR merges. Merge the PRs in order.

Do not stack PRs. When the first PR of a stack merges, the second PR gets `main` as its base. Its diff then has the check files and the code together, and the CI step "check changes in their own pull request" in `.github/workflows/checks.yaml` fails it.

Merge a PR that changes a check file before the PR that needs it. The CI step "check changes in their own pull request" keeps the two apart.

## End of a session

At the end of each session, write a handoff doc and open its PR.

1. Write the content as `.claude/skills/handoff/SKILL.md` says. Save it in the repo, not in `$TMPDIR`: `code/<project>/docs/handoff/<topic>-<YYYY-MM-DD>.md`. For work outside `code/`, use `docs/handoff/`.
2. Link the tracking issue and the research notes. Do not copy them.
3. Add one entry to the top of the list in `docs/handoff.md`, as its section "How to add one" says.

No hook makes this step. A `Stop` hook runs at the end of each turn, not only at the end of a session.
