# Delivery flow

Keep each issue, ADR and PR body short. Put the detail in the handoff and in `docs/research/`.

| Step | When | Output |
|---|---|---|
| 1. Decide | There is a choice to make | A tracking issue: the goal, the decisions, the list of PRs |
| 2. Record | After each step 1 | One PR: an ADR for each decision of the issue, and the spec if the project has one |
| 3. Build | Step 2 is merged, or the path has no step 2 | Small PRs: the code, and `design.md` if the design changed |
| 4. Hand off | A PR opens, or the session ends | A comment on the tracking issue |

## Which path

Say which path you take and its next step, in one line. Do each step of the path, in this order, each time. Create the issue when the owner agrees on the goal. With no issue, the PR body is the handoff.

| Work | Issue? | Path |
|---|---|---|
| Bug, clear cause | No | Failing test → fix → PR |
| Bug, unclear cause or for later | Yes | Issue with the symptom → find the cause → failing test → fix → PR |
| Small improvement | No | PR |
| Improvement with a choice to make | Yes | Issue → ADR PR → build PRs |
| New project | Yes | Issue → `design.md` PR → ADR PR → build PRs |

The ADR PR is step 2. → done: each decision in the issue has a merged ADR. A throwaway test can run before the ADR of a decision that its result can change. The build waits for that ADR too.

## What goes where

- **ADR** (`docs/adr/` of the project): why. One decision, in a few sentences.
- **`design.md`** (`docs/` of the project): how it works now.
- **`spec.yaml`**: what must exist. A hook checks it.
- **Tracking issue**: the state of the work, and the handoffs.

## PRs of an issue

- List them in merge order, each with `Needs: <items>` or `Needs: none`. Add the PR number when you open it.
- Put the ADR PR in the list, and name it in the `Needs` of each build PR.
- An approved issue is the go for all its PRs. Ask only about a decision or a blocker.
- Create each branch from `origin/main` after its needs merge. Give each ready PR its own subagent and worktree.
- Check files (specs, tests, hooks, workflows) go in their own PR, before the code. CI checks this.
- Write `Part of #<issue>` in each PR body, and `Closes #<issue>` in the last one.

## Session

One session does one step. "continue #<issue>" starts the next one.

1. **Start**, also after a compaction: read the issue, its newest `Handoff` comment, and the open PRs with their review threads.
2. **Work:** commit and push each finished part.
3. **Hand off:** add a comment to the issue, with all the detail that a new session needs. Leave out secrets and personal data. If a discussion stops before a decision, create the issue and hand off there.

```markdown
Handoff <YYYY-MM-DD HH:MM UTC>

**Done:** what changed, with links to the PRs
**Decisions:** what the owner decided, and why
**Next:** the first action of the next session
**Open:** review threads, questions, and what is not checked
**Traps:** what failed, and what to do instead
**Links:** research notes, files, and the skills to load
```

Move each fact that stays useful to a research note, an ADR or `design.md`. Handoffs from before 2026-12-28 are in `docs/handoff.md`.

## Spec

Ask the owner before the first spec of a project. Take each name from the primary source at a pinned version, and each value from an ADR. The steps are in `docs/agents/spec.md` of `code/gpu-inference` and of `code/agent-workload-identity`.
