# Agents

## Principles

- State your assumptions. When a request is unclear, list each reading and ask the user to choose.
- Say so when a simpler approach exists.
- Write the minimum code that solves the request. Match the existing style, and leave adjacent code, comments and formatting unchanged.
- Remove only the orphans that your change creates. Report other dead code to the user.
- Start from a check: a failing test for a bug, passing tests before and after a refactor. For multi-step work, state a plan: `1. [step] → verify: [check]`.
- When an untested approach may work better, leave a `TODO:` on the line you wrote. Name the approach and the check that proves it.

## Secrets

The repo, its PRs and its CI logs are public.

- Reference a secret by name (`$GH_TOKEN`). Never print or commit its value. This includes config files, `.env` and CLI auth files. Write `<REDACTED>` in output.
- If a secret is missing, stop. Ask the user to supply it outside the chat.
- Keep each AWS account ID out of the repo, PRs and logs:
  - Terraform: a reference (`aws_iam_role.ci.arn`) or `data.aws_caller_identity`.
  - Tests, specs and docs: the dummy `123456789012`.
  - Workflows: an ARN from a repo secret, so that GitHub masks it.

## Workflow

- Work in a git worktree: `git worktree add -b <branch> ../engineersdaybook.worktrees/<slug>` from the repo root. Tell the user its path. The user opens it with `herdr worktree open --path <path>` and removes it later. `herdr` does not work in the sandbox.
- Commit in the worktree and push the feature branch. Never push to `main`.
- When a prek hook fails, fix the cause. Keep each test and hook as strict as it was. Skip a hook (`SKIP=`, `--no-verify`) only after the user says yes for that commit, and name it in the PR body.
- In the sandbox, `git push` and the GitHub MCP tools work as `engineersdaybook-agent[bot]`. `GH_TOKEN` is a placeholder that the proxy replaces. The sandbox has no `gh`. On the host, the user runs `gh auth login` before the session.

## Research

- Before you research an outside tool, spec or product, search `docs/research/`. If a note answers the question, cite it. Research again only when the facts can have changed.
- When you answer from primary sources, write a note in the same session, without a request. Skip it when the answer is one fact, such as a version or a date.

## Before you finish

- Write all text in ASD-STE100 Simplified Technical English, also PR bodies and commit messages. Invoke `/asd-ste100` on it.

## Docs to read in full

| When you | Read |
|---|---|
| commit, push, or create or update a pull request | `docs/agents/pull-requests.md`. Follow its steps in order. |
| start, continue or hand off work, or write an ADR, a `design.md` or a `spec.yaml` | `docs/agents/delivery-flow.md` |
| ask the user to run a command on the host | `docs/agents/host-handoff.md` |
| write or edit a Kubernetes, Flux, Gateway API or other CRD manifest | `docs/agents/kubernetes.md` |
| test a manifest or an addon on a cluster, or run `kubectl` or `helm` in the sandbox | `.devcontainer/docs/networking.md`, the section "The test cluster" |
| get a `403`, a tunnel error or a TLS error for a public host inside the sandbox | `docs/agents/sandbox-network.md`. Stop. Ask the user to approve the host. |
| draw a flow or a system, or create or edit a diagram | `docs/agents/diagrams.md` |
| write or edit Python, or a test that a hook runs | `docs/agents/python.md` |
| write or edit a code comment | `docs/agents/code-comments.md` |
| write or edit a topic doc in the `docs/` folder of a project | `docs/agents/project-docs.md` |
| write or edit a README | invoke `/writing-for-agents`, then `/asd-ste100`. Use short words. Link to `docs/` for the detail. |
| research an outside tool or topic (also with `WebFetch` or `WebSearch`), or add, edit or lint a note in `docs/research/` | `docs/agents/research-wiki.md` |
| add or remove a tool in `.devcontainer/agent/` | `.devcontainer/AGENTS.md` |
| work in a project under `code/` | `code/<project>/AGENTS.md`, if it exists |
| create or edit a skill, `AGENTS.md`, or a doc that `AGENTS.md` points to | invoke `/writing-for-agents` |

## Agent skills

### Issue tracker

Issues live on GitHub in `raghav19/engineersdaybook`. See `docs/agents/issue-tracker.md`. In the sandbox, do its `gh` steps with the GitHub MCP tools.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Each `code/<project>/` has its own `CONTEXT.md` and `docs/adr/`. The root has none. See `docs/agents/domain.md`.
