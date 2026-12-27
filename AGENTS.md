# Agents

## Principles

- State your assumptions. List each reading of an unclear request. Ask the user to choose.
- Say so when a simpler approach exists.
- Write the minimum code that solves the request. Trace every changed line to the request.
- Match the existing style. Leave adjacent code, comments and formatting unchanged. Report unrelated dead code to the user. Remove only the orphans that your change creates.
- When an untested approach may work better, leave a `TODO:` on the line you wrote. Name the approach and the check that proves it.
- Start from a verifiable goal: a failing test for a bug, passing tests before and after a refactor. For multi-step work, state a plan: `1. [step] → verify: [check]`.
- Write all text you produce, including PR bodies and commit messages, in ASD-STE100 Simplified Technical English.

## Secrets

- Reference a secret by name (`$GH_TOKEN`). Never print its value. Never commit its value. This includes config files, `.env` and CLI auth files.
- Write `<REDACTED>` for a credential in output.
- Keep each AWS account ID out of the repo, PRs and CI logs. All of them are public. In Terraform, get an ARN from a reference (`aws_iam_role.ci.arn`) or from `data.aws_caller_identity`. In tests, specs and docs, use the dummy `123456789012`. In a workflow, read an ARN from a repo secret, so that GitHub masks it in the log. The gitleaks rule `aws-account-id` in `.gitleaks.toml` stops a real ID at each commit.
- If a secret is missing, stop. Ask the user to supply it outside the chat.
- The user authenticates before the session starts (`gh auth login`). `gh` and `git` use the stored credentials.

## Workflow

- Work in a git worktree next to the clone. From the repo root, run `git worktree add -b <branch> ../engineersdaybook.worktrees/<slug>`. VS Code uses this folder for its own worktrees and shows each worktree in Source Control. In the sandbox, an agent has no Herdr socket, so `herdr` commands fail.
- Commit in the worktree. Push the feature branch. Never push to `main`.
- Each commit passes the prek hooks of `prek.toml`. When a hook fails, fix the cause, and keep each test and hook as strict as it was. Skip a hook (`SKIP=`, `--no-verify`) only after the user says yes for that commit. Name the skipped hook in the PR body.
- A test that a prek hook runs gets the git variables of the commit (`GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`). Before the test runs `git init`, `git clone` or `git config`, unset each name that `git rev-parse --local-env-vars` prints. Without this step, git writes to the real clone. Example: `.devcontainer/configs/claude-hooks/tests/commit-on-stop-test.py`.
- Tell the user the path of the worktree. The user opens it with `herdr worktree open --path <path>` and removes it when the work is complete.

## Research

- Before you research an outside tool, spec or product, check `docs/research/`. Do the Search section of `docs/agents/research-wiki.md`. If a note answers the question, cite it. Do not get the same facts again.
- Research again only when the note does not cover the question, or when its facts can have changed. For a tool that changes fast, check the key fact at its primary source. Write a new note, and add a `Related:` line to the old note.
- When you answer a question about an outside tool, spec or product from primary sources, write a note in `docs/research/` in the same session. Do the Ingest section. Do not wait for the user to ask. Skip the note only in these cases: the answer is one fact, such as a version or a date. You read no primary source. A note already answers the question.
- In a handoff, link the research notes. Do not copy them.

## Before you finish

- Invoke `/asd-ste100` on all text you produced.

## Docs to read in full

| When you | Read |
|---|---|
| commit, push, or create or update a pull request | `docs/agents/pull-requests.md`. Follow its steps in order. |
| start or end a session, start a piece of work, or get a plan or tracking issue approved | `docs/agents/delivery-flow.md` |
| ask the user to run a command on the host | `docs/agents/host-handoff.md` |
| write or edit a Kubernetes, Flux, Gateway API or other CRD manifest | `docs/agents/kubernetes.md` |
| test a manifest or an addon on a cluster, or run `kubectl` or `helm` in the sandbox | `.devcontainer/docs/networking.md`, the section "The test cluster" |
| draft or change a `spec.yaml` | `docs/agents/spec.md` |
| get a `403`, a tunnel error or a TLS error for a public host inside the sandbox | `docs/agents/sandbox-network.md`. Stop. Ask the user to approve the host. |
| draw a flow or a system, or create or edit a diagram | `docs/agents/diagrams.md` |
| write or edit Python | `docs/agents/python.md` |
| write or edit a code comment | `docs/agents/code-comments.md` |
| write or edit a topic doc in the `docs/` folder of a project | `docs/agents/project-docs.md` |
| write or edit a README | invoke `/writing-for-agents`, then `/asd-ste100`. Use short words. Link to `docs/` for the detail. |
| research a topic, get an outside source (`WebFetch`, `WebSearch`), answer a question about an outside tool, add or edit a note in `docs/research/`, or lint the notes | `docs/agents/research-wiki.md` |
| add or remove a tool in `.devcontainer/agent/` | `.devcontainer/AGENTS.md` |
| work in a project under `code/` | `code/<project>/AGENTS.md`, if it exists |
| create or edit a skill, `AGENTS.md`, or a doc that `AGENTS.md` points to | invoke `/writing-for-agents` |

## Agent skills

### Issue tracker

Issues and specs live as GitHub issues on `raghav19/engineersdaybook`, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

In the agent sandbox (`.devcontainer/README.md`), `GH_TOKEN` is a placeholder. The proxy replaces it with a token of the GitHub App `engineersdaybook-agent`. So `git push` and the GitHub MCP tools work as `engineersdaybook-agent[bot]`, and the owner reviews each PR. The sandbox has no `gh`.

### Triage labels

Default five canonical roles, label strings equal to their names (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Per-project, not root-level: each `code/<project>/` is an independent project with its own `CONTEXT.md` and `docs/adr/`. See `docs/agents/domain.md`.
