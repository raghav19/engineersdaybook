# Delivery flow

All work in this repo follows this flow. Keep each issue, ADR and PR body short. Put the detail in the handoff and in `docs/research/`, and link it.

| Step | When | Output |
|---|---|---|
| 1. Decide | There is a choice to make | A tracking issue: the goal, the decisions, the list of PRs |
| 2. Record | The choice needs an ADR, or changes a `spec.yaml` | One PR: the ADR, and the spec if the project has one |
| 3. Build | Always | One or more small PRs: the code, and `design.md` if the design changed |
| 4. Hand off | You open a PR, or the session ends | A handoff comment on the tracking issue |

- Start step 3 after the PR of step 2 merges.
- Check files (specs, tests, hooks, workflows) go in their own PR, before the code that needs them. CI fails a PR that mixes them with code. The list is in `.github/workflows/checks.yaml`.

## Which path

Say which path you take, in one line. Create the issue (`mcp__github__issue_write`) when the owner agrees on the goal. With no issue, the PR body is the handoff.

| Work | Issue? | Path |
|---|---|---|
| Bug, clear cause | No | Failing test → fix → PR |
| Bug, unclear cause or for later | Yes | Issue with the symptom → find the cause → failing test → fix → PR |
| Small improvement | No | PR |
| Improvement with a choice to make | Yes | Issue → ADR or spec PR, if needed → build PRs |
| New project | Yes | Issue → `design.md` PR → ADR or spec PR, if needed → build PRs |

## What goes where

| File | Holds |
|---|---|
| `docs/adr/` of the project | Why: one decision in each file, in a few sentences (skill `domain-modeling`) |
| `docs/design.md` of the project | How the project works now. A new project starts with it, in its own PR. |
| `spec.yaml` | What must exist, as data that a hook checks |
| Tracking issue | The state of the work, and the handoffs |

## Tracking issue

- List the PRs in merge order as a task list. Give each one `Needs: <items>` or `Needs: none`. A PR is ready after all its needs merge. Add the number of each PR when you open it.
- When the owner approves the issue, do each PR in it. Ask only about a decision or a blocker.
- Create each branch from `origin/main` when its PR is ready. A PR never starts from the branch of another PR.
- When more than one PR is ready, give each one a subagent with its own worktree. Only the main session edits the issue.
- Start each PR body with `Part of #<issue>`. Write `Closes #<issue>` in the last one.

## Session and handoff

One session does one step. A new session continues with "continue #<issue>".

1. **Start.** Read the issue and its newest `Handoff` comment (`mcp__github__issue_read`). Read the open PRs with their review threads (`mcp__github__pull_request_read`). Do this again after a compaction.
2. **Work.** Commit and push each finished part.
3. **Hand off.** Add a comment to the issue (`mcp__github__add_issue_comment`). Give all the detail that the next session needs. The issue is public, so leave out secrets and personal data.

```markdown
Handoff <YYYY-MM-DD HH:MM UTC>

**Done:** what changed, with links to the PRs
**Decisions:** what the owner decided, and why
**Next:** the first action of the next session
**Open:** review threads, questions, and what is not checked
**Traps:** what failed, and what to do instead
**Links:** research notes, files, and the skills to load
```

- The handoff is complete when a new session can continue from the issue and git alone.
- If a discussion stops before a decision, create the issue and write the handoff there.
- Move each fact that stays useful after the work to a research note, an ADR or `design.md`.

Work from before 2026-12-28 can have its handoff in `docs/handoff.md`.

## Spec

A project has a spec only when a hook can check it. Ask the owner before you add the first spec of a project.

| Project | Steps to write the spec |
|---|---|
| `code/gpu-inference` | `code/gpu-inference/docs/agents/spec.md` |
| `code/agent-workload-identity` | `code/agent-workload-identity/docs/agents/spec.md` |

- Take each name from the primary source, at a pinned version. Take each value from an ADR.
- When the code needs a different spec, go back to step 2.
