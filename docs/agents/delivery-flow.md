# Delivery flow

Each piece of work in a project under `code/` goes through these three phases, in order. Each phase can have more than one pull request. The tracking issue lists all of them in merge order (see "Tracking issue"). Start a phase only after each pull request of the phase before it merges.

| Phase | The agent does | Output | Pull request | Check |
|---|---|---|---|---|
| 1. Design | Works in plan mode with the owner. | `code/<project>/docs/design.md` | Design only | Owner review |
| 2. Decision | Writes the ADR with the skill `domain-modeling`, in `code/<project>/docs/adr/`. Writes the spec from the ADR, as `docs/agents/specs.md` says. For a Terraform module, the spec is a contract of four files. | ADR and spec | ADR and spec together | The owner reviews each spec entry against its ADR |
| 3. Build | Writes the code from the spec, as the `AGENTS.md` of the project says. | Code | Code only | The hooks, CI, and owner review |

The part of the agent ends when the last pull request of phase 3 merges. The `AGENTS.md` of the project tells how the change goes live and how to check it.

## Tracking issue

1. At the start of a piece of work, create one tracking issue with the GitHub MCP tool `mcp__github__issue_write`. The sandbox has no `gh`, so use the MCP tool for each step of `docs/agents/issue-tracker.md`.
2. In the issue body, list the pull requests in merge order as a task list. Give each item `Needs: <item numbers>` (the items that must merge first), or `Needs: none`. A PR is **ready** when each item in its `Needs` is merged. Example: issue #700.
3. Open many small pull requests, not one large pull request. Follow `docs/agents/pull-requests.md` for each one.
4. Start each PR body with `Part of #<issue>` and the place of the PR in the merge order. In the last PR body, write `Closes #<issue>`.

## Merge order

Create each branch from `origin/main` when its PR is ready.

Do not stack PRs. When the first PR of a stack merges, the second PR gets `main` as its base. Its diff then has the check files and the code together, and the CI step "check changes in their own pull request" in `.github/workflows/checks.yaml` fails it.

Merge a PR that changes a check file before the PR that needs it. The CI step "check changes in their own pull request" keeps the two apart.

## Sessions

An approved plan or tracking issue is the go for each PR of its task list. Ask the user only about a decision or a blocker.

A session does each ready PR of the tracking issue:

- One ready PR: the session does step 2 for it.
- More than one ready PR: start one subagent for each, in the same session. Give each subagent its own worktree and the link to the tracking issue. Each subagent does step 2 for its PR, with a fresh context. The session keeps only the reports, and does the edits of the tracking issue and the handoff itself.

The subagents keep the session far from the compaction point.

1. Start. The owner starts the session with "continue #<issue>". Read the tracking issue with its comments (`mcp__github__issue_read`), and the open PRs with their review threads. The newest handoff is the newest comment that starts with `Handoff`. → done: you can name each ready PR and each open review thread.
2. Work. Keep the state on disk all the time. Commit and push each finished step. When you open the PR, add its number to the task list of the tracking issue. → done: a new session can continue from git and the issue alone.
3. End. Read the task list again. When a merge made a PR ready, go to step 2 for it in this session. When each open PR waits for a review or a merge, end the session. Each session ends with one handoff comment on the tracking issue. This includes a session with no new PR, for example a design session or a review session. Add the comment with `mcp__github__add_issue_comment`, then end the session.
   - Start the comment with `Handoff <YYYY-MM-DD HH:MM UTC>`.
   - Write the content as `.claude/skills/handoff/SKILL.md` says. Give what this session did, the decisions of the owner, and the next step.
   - Name each PR that is still in review, and its open review threads.
   - Link the PRs and the research notes. Do not copy them.
   → done: the issue has the handoff comment of this session.

After a compaction, read the tracking issue and its newest `Handoff` comment again before the next step.

No hook makes these steps. A `Stop` hook runs at the end of each turn, not only at the end of a session.
