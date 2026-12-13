# Handoff: GPU inference lab, the locked spec and the gates of the harness

Written on 2026-12-13 at 16:30 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs and the sandbox.
Read first: `AGENTS.md`, `code/gpu-inference/AGENTS.md` (the section Controls), `docs/agents/pull-requests.md` and the earlier handoff [`gpu-inference-harness-end-state-2026-12-13.md`](gpu-inference-harness-end-state-2026-12-13.md).
The decisions and the traps of the earlier handoffs still apply, except where this document changes them.

## Goal

A long-running agent implements the Terraform until all checks pass. The checks are deterministic, and the agent cannot weaken them. The owner reviews and merges each PR. This session answered the open question of the earlier handoff: the owner approves a spec, and a hook compares each plan with it.

## State of the work

The owner merged all PRs.

| PR | What |
|---|---|
| #675 | The Stop hook `prek-on-stop.sh` blocks the stop for up to 3 fix rounds. A new user message starts the count again. Test: `tests/prek-on-stop-test.sh` |
| #676 | CI step "prek with the prek.toml of the base branch" |
| #677 | `permissions.ask` in `managed-settings.json` for an edit of `prek.toml`, `spec.yaml`, the lint configs, workflows, `lib/hooks/**`, `claude-hooks/**`, `tests/**` and `*.tftest.hcl` |
| #678 | `components/account/spec.yaml`: the state bucket resources and their values |
| #679 | `lib/hooks/check-spec.py` (uv, PyYAML) and its test. `terraform-test.sh` is one command for each check. CI installs `uv` and Python |
| #680 | The edit hook `prek-on-edit.sh` runs prek on all uncommitted files, with no file-type filter |
| #681 | `check-spec.py` prints the path and both values of each difference |
| #682 | CI step "terraform tests of the base branch": the tests, specs and hooks of `main` against the Terraform of the PR |
| #683 | CI step "test and spec changes in their own pull request". The line "Base test gate" in `code/gpu-inference/AGENTS.md` |
| #684 | `ask-before-skip.sh` does not ask for an empty `SKIP=`. Test: `tests/ask-before-skip-test.sh` |

Also merged in this session: #672 (research note on custom conditions) and #673 (input validation of `account` and the guard table).

## Decisions of the owner in this session

| Topic | Choice |
|---|---|
| Spec | YAML and Python. One `spec.yaml` next to each component. The agent drafts it. The owner approves it |
| Lock | The agent does not change an approved test or spec. `ask` rules in the sandbox, and the base-branch steps in CI |
| Change of an approved expectation | Two PRs. PR 1 relaxes the test or spec, with no `.tf` change. PR 2, after the merge of PR 1, has the code and the new expectation. CI enforces the split (memory: `relax-then-change-test-flow.md`) |
| Stop hook | Up to 3 fix rounds, then the agent can stop |
| Input validation | Three kinds: the naming convention, the AWS limits of a name (shortest and longest), and each expected key of a map or list. One bad value breaks one rule only. Test each length limit at its edges |
| Mock plan and real plan | The spec check runs on the mock plans now. A real plan comes later, in a CI plan job with a read-only OIDC role |
| Merge | A human merges each PR. Cheap gates run early |
| Credentials | GHCR package access for the repo. OIDC for each other service |
| Way of work | Explain first. Build one step after a go from the owner (memory: `understand-first-then-build-one.md`) |

## The gates now

| Where | Gate | What it does |
|---|---|---|
| Sandbox, each edit | `prek-on-edit.sh` (PostToolUse) | prek on all uncommitted files. A failure goes back to the agent. The edit stays |
| Sandbox, each stop | `prek-on-stop.sh` (Stop) | prek on the changed files. Blocks the stop for up to 3 rounds |
| Sandbox, each commit | git pre-commit hook | prek on the staged files |
| Sandbox, an edit of a check | `permissions.ask` | The owner says yes or no |
| Sandbox, a hook skip | `ask-before-skip.sh` (PreToolUse) | Asks for a non-empty `SKIP=` or `--no-verify` |
| CI, job `prek` | step `prek` | The hooks of the PR's `prek.toml` |
| CI, job `prek` | base `prek.toml` | The hooks of `main`, so a PR cannot delete a hook |
| CI, job `prek` | base Terraform tests | The `*.tftest.hcl`, `spec.yaml` and `lib/hooks` of `main` against the PR's Terraform |
| CI, job `prek` | split rule | Fails when a PR changes an existing test or spec and a `.tf` file |
| GitHub | ruleset of `main` | Required check `prek`, 1 approval of the code owner |

The `terraform test` step runs `terraform-test.sh`. For each component it runs `terraform test` with `mock_provider`, then `check-names.py` and `check-spec.py` on the plans of `terraform test -json -verbose`.

## Next steps

| # | Work | Check |
|---|---|---|
| 1 | Run one real task through the harness. In PR 1 the agent drafts the spec and the tests of the next component. In PR 2 it writes the Terraform | The two PRs are green. Note each point where the harness blocks the work or leaks |
| 2 | Prove the split rule in CI: a test PR that changes a test and a `.tf` file | The step "test and spec changes in their own pull request" is red. Close the PR |
| 3 | The CI plan job: a real `terraform plan` with a read-only OIDC role. `check-spec.py` reads `terraform show -json`. No delete in a plan. See [`gpu-inference-ci-plan-apply-2026-12-12.md`](gpu-inference-ci-plan-apply-2026-12-12.md) | A plan with a spec difference fails the job |
| 4 | A PreToolUse hook that asks when a Bash command writes to a locked path | `sed -i` on a `.tftest.hcl` file asks the owner |
| 5 | The `checks.yaml` gap: a PR can delete a CI step from its own copy. Options: `pull_request_target` for the `git diff` steps only, or a ruleset that requires a workflow (not checked for a personal account) | A PR that deletes the split step still fails |
| 6 | For `storage`: an `inputs` list in `spec.yaml` and a hook that checks an `expect_failures` run for each validation | A validation with no run fails |
| 7 | For `network`: `check-spec.py` compares some lists as sets, not by index | A list in a new order passes |

## Not verified

- The `ask` rules and the new hooks in a running agent. The files in `/run/sandbox/configs/` are the new versions. No one tested a live `ask` prompt after the restart.
- An `ask` rule against a shell write (`sed -i`, a heredoc). It can go around the rule. CI catches a weakened test later.
- A red run of the split rule in CI. The 6 cases ran in the sandbox on uncommitted files only.
- Whether the owner has a bypass on the ruleset of `main`.

## Traps

- **`/tmp` is noexec in the sandbox.** A test that runs a script from `mktemp -d` fails with `Permission denied`. Use a folder next to the worktree.
- **`yq -o json <missing file>` prints the usage and exits 0.** Give an explicit `.` expression.
- **ty in prek sees only the image Python.** A PEP 723 dependency needs `# ty: ignore[import-not-found]`. CI must install the same Python (`runtimes.toml`), else ty warns about an unused ignore.
- **A Bash command with the text `SKIP=x` or `--no-verify` asks the owner,** also inside a commit message. Write "SKIP" without `=`.
- **The two base-branch steps and the split step are in one job.** A PR that edits `checks.yaml` can change them. The owner review is the guard today.
- **`expect_failures` plans 0 resources.** The spec check sees no plan from such a run.

## Research

- [`agent-harness-controls.md`](../../../../docs/research/agent-harness-controls.md): ranks 3, 7, 8 and 10.
- [`claude-code-hooks-for-checks.md`](../../../../docs/research/claude-code-hooks-for-checks.md).
- [`terraform-custom-conditions.md`](../../../../docs/research/terraform-custom-conditions.md).

## Suggested skills

- `terraform-test`: the mock tests and the `expect_failures` runs.
- `update-config`: the hooks and the `ask` rules in the managed settings.
- `pr`: for the PR body.
- `asd-ste100`: required before you finish a change.
