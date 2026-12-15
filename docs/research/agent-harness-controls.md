# Harness controls to add to the agent workflow

Question: Which harness controls must the owner add to the agent workflow of this repo, after the controls of 2026-12-12? A harness control is a part around Claude Code. It tells the agent that it is wrong, or it stops the agent. Examples: tests, hooks, CI gates, policies, review gates and sandbox rules.

Source: read on 2026-12-12. The Claude Code docs as raw Markdown: https://code.claude.com/docs/en/hooks.md , https://code.claude.com/docs/en/permissions.md , https://code.claude.com/docs/en/hooks-guide.md , https://code.claude.com/docs/en/code-review-local.md . Six GitHub docs pages, as article bodies of docs.github.com. They are about rulesets, the rules of rulesets, code owners, approvals, environments and workflow events. Six Terraform v1.17.x pages from `hashicorp/web-unified-docs`, branch `main`. They are about `plan`, the `check` block, validation, tests, the JSON format and the `resource` block. The AWS managed policy reference for `ReadOnlyAccess` and `ViewOnlyAccess`, and the Budgets controls page. The READMEs and docs of `open-policy-agent/conftest`, `infracost/infracost`, `zizmorcore/zizmor` and the pytest `tmp_path` doc. The GitHub REST API (reads) for the branch protection, the rulesets and the check runs of this repo. `prek` 0.6.1 and `jactionlint` 2.7.1 in the agent sandbox.
Related: [terraform-custom-conditions](terraform-custom-conditions.md): agrees that a failed `check` assert only warns, and maps preconditions, postconditions and `check` blocks to the gpu-inference components.
Related: [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): the HCP Terraform CLI gates API deletes with a session grant and calls the gate "a safety rail, not a security boundary". This agrees with rank 2: the IAM role is the boundary. Its Waza evals are a model for rank 16.
Related: [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md): answers the open item of rank 7. A trivy custom check on a plan sees only the `input.aws.*` schema, so conftest is the tool for a plan policy. It also tests one generic Rego file that compares a plan with `spec.yaml`.
Related: [kubernetes-manifest-harness](kubernetes-manifest-harness.md): maps the same phases (prek on edit and stop, CI, a live gate) to the Kubernetes manifests of gpu-inference.
Related: [long-running-agent-handoff](long-running-agent-handoff.md): agrees that `SessionStart` stdout goes into the context. Adds the `compact` source, the `PreCompact` block and the auto-compact keys.

Status on 2026-12-12 at 17:55 UTC, after this note: rank 1 is done. PR #647 added `CODEOWNERS`, and the owner set a ruleset on `main` with the required check `prek`, no force push and 1 approval with code owner review. PR #648 gave the agent its own GitHub App, so the owner can approve agent PRs. The owner rejected rank 12: no `pre-push` hook. Handoff: `docs/handoff/harness-trivy-2026-12-12.md`.

Evidence tags: **[primary]** means the docs, source or release page of the project. **[repo]** means a file in this repo or a GitHub API read of this repo on 2026-12-12. **[measured]** means a command in the agent sandbox on 2026-12-12. **[inference]** means a conclusion from the facts, not read in a source. **unverified** means no primary source was read.

## Answer

The local controls are strong. The server side is weak. Today an agent can make every local check green by a change to the check itself. The merge to `main` does not need a green CI run.

Ranked by value for this lab:

| Rank | Control | What it catches in this repo | Tool | Where | Effort |
|---|---|---|---|---|---|
| 1 | Make `prek` a required check on `main` for everyone. Block force pushes. Remove the review rule that the owner cannot meet. | The branch protection of `main` has no required check, allows force pushes, and lets admins bypass it. So a red `checks` run does not stop a merge. | GitHub branch protection (or a ruleset) | GitHub, set on the host | S |
| 2 | Give the sandbox a read-only AWS role, and add `ask` rules for `terraform apply`, `destroy`, `import`, `state`, `just bootstrap` and `aws … delete-*`. | The proxy signs all methods on `*.amazonaws.com` with the `admin` role (AdministratorAccess). `Bash` is in `allow`. One wrong command can delete AWS resources. | IAM role (`ReadOnlyAccess`, later `ViewOnlyAccess`), managed `permissions.ask` | IAM, Claude permissions | S–M |
| 3 | Guard the harness files: `ask` rules for an edit of `prek.toml`, tests, workflows and lint configs. In CI, also run the hooks of the `prek.toml` of the base branch. | `checks.yaml` runs the `prek.toml` of the PR. A PR that removes a hook, adds an `exclude`, or weakens an `assert` in `state_bucket.tftest.hcl` passes its own gate. | managed `permissions.ask` with `Edit(...)`, `prek run -c` | Claude permissions, CI | S |
| 4 | Golden-file and error tests for `config-builder`. | `tools/config-builder/config_builder.py` has 5 rules in its docstring and no test. Only `--help` runs in CI. | pytest 9.2 with `tmp_path`, a prek `system` hook | prek, CI | S |
| 5 | Run the Stop hook script also on `SubagentStop`. | A subagent that writes code in a worktree stops with no prek run. The Stop hook fires only for the main agent. | Claude Code `SubagentStop` hook | Claude hook | S |
| 6 | Change the jactionlint profile from `correctness` to `default`. | 10 security findings in 5 workflows today: workflow-level `pull-requests: write`, `persist-credentials` not set, pipes without `pipefail`. | jactionlint 2.7.1 (already in prek) | prek, CI | S |
| 7 | A plan policy in the CI plan job: no `delete` or replace in the kept components. | `prevent_destroy` does not stop a destroy when an agent removes the resource block. An agent can delete the block of the state bucket or the budget. | conftest 0.71.1 on `terraform show -json` | CI plan job | M |
| 8 | Post-apply checks in the CI apply job: a second plan must be empty, and the "Check:" lines of `plan.md` must pass. | An apply that does not converge (the flow log policy trap in `plan.md`), and a resource that exists but has the wrong setting. | `terraform plan -detailed-exitcode`, AWS CLI, optional `check` blocks | CI apply job | M |
| 9 | A required reviewer on the environment of the apply job. | An apply after a merge by mistake. The environment secrets wait for the approval. | GitHub environment protection | GitHub | S |
| 10 | Drift detection: a scheduled plan of `account` and `storage`. | A console change to a kept part, for example the budget or the bucket policy. | scheduled workflow, `plan -detailed-exitcode` | CI | M |
| 11 | Fast feedback after each edit. | A format or lint error found only at the end of the turn. | Claude Code `PostToolUse` hook on `Edit|Write` | Claude hook | S |
| 12 | A read-only `pre-push` git hook. | A push that skips step 5 of `pull-requests.md`. | `prek hook-impl --hook-type=pre-push` | git hook in `/run/sandbox/configs/git-hooks` | S |
| 13 | Session context at the start. | An agent that starts on `main`, or does not know which hooks fail in the sandbox. | Claude Code `SessionStart` hook | Claude hook | S |
| 14 | An LLM review gate. | Logic errors that no hook finds. | `/code-review`, or a `type: "agent"` Stop hook | Claude session | M |
| 15 | Cost guards past the planned budget. | Spend that the budget alert reports too late. | AWS Budgets actions. infracost (low fit) | AWS, CI | M |
| 16 | Evals of agent behavior. | A rule in `AGENTS.md` that the agent does not follow. | `/eval-builder` or own scripts | outside the loop | L |

Do these 3 first:

1. **Rank 1, the merge gate.** It is a settings change with no code. All other controls become binding only when a red check stops the merge.
2. **Rank 2, the AWS role.** It has the largest blast radius: the agent can write to the real AWS account now. The memory file says that plan and apply move to CI. Then the sandbox needs no write access.
3. **Rank 3, the harness-file guard.** It closes the loop where the agent edits the check to pass the check. The cost is a few lines in the managed settings and one CI step.

## Rank 1: the merge gate on `main`

| Claim | Source |
|---|---|
| The branch protection of `main`: `required_status_checks.contexts` and `checks` are empty, `strict` is `true`. `enforce_admins` is `false`. `allow_force_pushes` is `true`. 1 approving review, code owner reviews and last push approval are required. | [repo] `GET /repos/raghav19/engineersdaybook/branches/main/protection` |
| The repo has no rulesets, and no `CODEOWNERS` file in the root, `docs/` or `.github/`. | [repo] `GET …/rulesets` returns `[]`. `ls` |
| PR #645: the author is `raghav19` and the merger is `raghav19`. The agent pushes with the token of the owner. | [repo] `GET …/pulls/645` |
| The CI check of a PR has the name `prek`, from the app `github-actions`. | [repo] `GET …/commits/<sha>/check-runs` of PR #645 |
| "Pull request authors cannot approve their own pull requests." | [primary] GitHub docs, "Approving a pull request with required reviews" |
| "After enabling required status checks, all required status checks must pass before collaborators can merge changes." | [primary] GitHub docs, "Available rules for rulesets", "Require status checks to pass before merging" |
| "Any person or integration with write permissions to a repository can set the state of any status check." A rule can name the app that must set the check. | [primary] same section |
| "Block force pushes" is a rule. Rulesets and branch protection rules layer, and the most restrictive rule applies. | [primary] "Available rules for rulesets", "About rulesets" |
| `security-controls.md` says that the branch protection of `main` must block a direct write by `push_files` and `create_or_update_file`. The `Bash` deny rules for a force push are text matches. | [repo] `.devcontainer/docs/security-controls.md`, "Gaps" |

Result [inference]: the owner merges as an admin who bypasses the review rule. The same bypass also skips required checks, so a check alone does not bind. The proposal has 4 settings. Add `prek` as a required check with `github-actions` as its source. Set `enforce_admins` to `true` and `allow_force_pushes` to `false`. Set the required reviews to 0, and keep "require a pull request". The owner can then merge a green PR without a second person. The agent cannot set a fake `prek` status, because the proxy refuses REST writes other than issues and pulls ([repo] `.devcontainer/policy/agent.yaml`). The sandbox cannot change the settings. The owner does it on the host or in the web UI.

Not checked: a required review count of 0 together with "require a pull request" in the classic branch protection API. Whether repository rulesets are on the Free plan for a public repo: the docs page that we read names only the organization rulesets.

## Rank 2: the AWS role of the sandbox

| Claim | Source |
|---|---|
| `agent.yaml` allows all methods on `*.amazonaws.com`. The transform `aws_auth` signs each request with the role of `just aws-creds`. A comment says: "The permission set of the role is the limit." | [repo] `.devcontainer/policy/agent.yaml` |
| The role `admin` has AdministratorAccess. | [repo] memory file `aws-cli-auth-iam-user-assume-role.md`. Research: [iron-proxy-aws-auth](iron-proxy-aws-auth.md) |
| The managed settings allow `Bash` with no prompt. | [repo] `.devcontainer/configs/managed-settings.json` |
| The rules apply in this order: deny, then ask, then allow. "A matching ask rule prompts even when a more specific allow rule also matches." | [primary] permissions, "Manage permissions" |
| Deny and ask rules match each subcommand, also in `$()` and in a `for` loop. They match past any leading `VAR=value`. | [primary] permissions, "Compound commands" and "Wrappers" |
| A Bash rule "isn't a security boundary around the program". `/usr/bin/git` or `sh -c '…'` passes. | [primary] permissions, "What a Bash rule doesn't match" |
| `ReadOnlyAccess` has `s3:Get*`, `s3:List*`, `ssm:Get*` and `secretsmanager:Describe*`, but not `secretsmanager:GetSecretValue`. | [primary] https://docs.aws.amazon.com/aws-managed-policy/latest/reference/ReadOnlyAccess.html |
| `ViewOnlyAccess` "grants permissions to view resources and basic metadata". Its S3 actions are only `ListAllMyBuckets`, `ListBucket` and `ListMultiRegionAccessPoints`. | [primary] https://docs.aws.amazon.com/aws-managed-policy/latest/reference/ViewOnlyAccess.html |

Result [inference]: the IAM role is the boundary. The `ask` rules only catch the usual form of a command. Step 1: a role with `ReadOnlyAccess` for the sandbox, because `terraform plan` reads the state (`s3:GetObject`). The state can hold secrets, and `ReadOnlyAccess` can read it. Step 2: after the CI plan job exists, `ViewOnlyAccess`. Example `ask` rules for the managed settings: `Bash(terraform apply *)`, `Bash(terraform destroy *)`, `Bash(terraform import *)`, `Bash(terraform state *)`, `Bash(just *tf-apply*)`, `Bash(just *tf-destroy*)`, `Bash(just bootstrap*)`, `Bash(aws * delete-*)`, `Bash(aws * terminate-*)`.

## Rank 3: the harness-file guard

| Claim | Source |
|---|---|
| `checks.yaml` runs `prek run --from-ref "$BASE" --to-ref HEAD`. prek reads the `prek.toml` of the checkout, which is the PR. | [repo] `.github/workflows/checks.yaml` |
| `prek` has the global option `-c, --config <CONFIG>`, "Path to alternate config file". | [measured] `prek run --help`, prek 0.6.1 |
| `Edit` rules apply to all built-in tools that edit files. A bare file name matches at any depth. From v2.1.325, the anchors include each additional directory (the worktrees folder). | [primary] permissions, "Read and Edit" and "How deep a pattern matches". The sandbox has v2.1.341 [measured] |
| "Claude can still change the protected files with shell commands." An `Edit` deny rule also applies to `sed`, `tee` and redirects that Claude Code can analyze. | [primary] hooks-guide, "Block edits to protected files". permissions, "Read and Edit" |

Result [inference]: two parts.

- In the managed settings, `ask` (not `deny`) rules, because the agent must still add hooks: `Edit(prek.toml)`, `Edit(ruff.toml)`, `Edit(ty.toml)`, `Edit(.tflint.hcl)`, `Edit(.github/jactionlint.yaml)`, `Edit(.github/workflows/**)`, `Edit(**/tests/**)`, `Edit(**/*.tftest.hcl)`, `Edit(lib/hooks/**)`.
- In `checks.yaml`, a second step: `git show "$BASE:prek.toml" > "$RUNNER_TEMP/prek-base.toml"`, then `prek run -c "$RUNNER_TEMP/prek-base.toml" --from-ref "$BASE" --to-ref HEAD`. A removed hook or a new `exclude` then fails in CI. Limit: a local hook calls a script of the PR tree, for example `lib/hooks/terraform-test.sh`. A weak script still passes. The `ask` rule on `lib/hooks/**` covers that path.

CODEOWNERS does not help here [inference]. Its review rule needs a second person, and the author cannot approve the own PR.

## Rank 4: tests for `config-builder`

| Claim | Source |
|---|---|
| The docstring of `config_builder.py` lists 5 rules. A lower level wins. The same name twice in one level is an error. A value is never a list. A lower level replaces a whole map. A name that no `setters.yaml` lists is an error. Each error path calls `sys.exit` with a message. | [repo] `code/gpu-inference/tools/config-builder/config_builder.py` |
| The tools workflow builds the image and runs `--help` only. The repo has no pytest. | [repo] `.github/workflows/gpu-inference-tools-publisher.yaml`, `rg pytest` |
| The `ty-check` hook excludes `/tools/`. | [repo] `prek.toml` |
| pytest 9.2.0 is the latest release (2026-10-27). The `tmp_path` fixture gives each test a new temporary folder as a `pathlib.Path`. | [primary] https://github.com/pytest-dev/pytest/releases , `doc/en/how-to/tmp_path.rst` |
| The proxy allows `pypi.org` and `files.pythonhosted.org`. `uv` 0.13 is in `runtimes.toml`. | [repo] `.devcontainer/policy/agent.yaml`, `.devcontainer/agent/tools/runtimes.toml` |

Result [inference]: write one golden test. It runs the tool on a small `config/` tree in `tests/fixtures/` and compares the output with an expected `values.yaml`. Then write one test for each error rule, with `pytest.raises(SystemExit)` and the message. Add `pytest` to a `test` group in `pyproject.toml`. A prek `system` hook runs `uv run --project code/gpu-inference/tools/config-builder --group test pytest` for files under that folder. `checks.yaml` must then copy `runtimes.toml` and install `uv`.

## Rank 5: Claude Code hook events

| Claim | Source |
|---|---|
| `SubagentStop` runs when a subagent has finished. Exit 2 "prevents the subagent from stopping". Its input has `stop_hook_active` and the common fields with `cwd`. | [primary] hooks, "SubagentStop" and "Exit code 2 behavior per event" |
| `PostToolUse` cannot block. Exit 2 "shows stderr to Claude; the tool already ran". `decision: "block"` adds the reason next to the tool result. | [primary] hooks, "PostToolUse decision control" |
| A `PostToolUse` hook on `Edit|Write` does not run when a Bash command changes the file. `FileChanged` covers each writer. | [primary] hooks, "PostToolUse" |
| `SessionStart` supports only `command` and `mcp_tool` hooks. Plain stdout goes into the context of Claude. Exit 2 does not block. | [primary] hooks, "SessionStart" |
| `prompt` and `agent` hooks work on `Stop`, `SubagentStop`, `PreToolUse` and `PostToolUse`. "Agent hooks are experimental." They run in `dontAsk` mode, up to 50 turns. | [primary] hooks, "Prompt-based hooks" and "Agent-based hooks" |
| A `ConfigChange` hook cannot block a change of `policy_settings`. | [primary] hooks, "ConfigChange decision control" |
| `/code-review` reviews the changes of the branch in the session, on any plan. | [primary] code-review-local |
| Earlier note: only managed hooks run, `stop_hook_active` is the loop guard. | [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md) |

Result [inference]: rank 5 is one more entry in `managed-settings.json` that calls `prek-on-stop.sh`. The script reads `cwd` and `stop_hook_active`, and both fields exist in the `SubagentStop` input. Ranks 11, 13 and 14 add speed or context, not a new gate. The Stop hook already runs the same hooks at the end of each turn.

## Rank 6: workflow security rules

| Claim | Source |
|---|---|
| `.github/jactionlint.yaml` sets `profile: correctness`. | [repo] |
| The `default` profile adds the security and policy rules. jactionlint's security rules follow the audits of zizmor. | [jactionlint-vs-actionlint](jactionlint-vs-actionlint.md) |
| `jactionlint --profile default .github/workflows/*.yaml` reports 10 findings: 4 `pipeline-without-pipefail`, 2 `artipacked`, 2 `excessive-permissions`, 1 `concurrency-limits`, 1 `shellcheck`. | [measured] jactionlint 2.7.1 |
| zizmor v1.33.1 (2026-11-22) finds template injection, credential persistence and excessive permissions. Without a token it runs offline. It has a pre-commit hook that works with prek. mise has `aqua:zizmorcore/zizmor`. | [primary] zizmor README, `docs/usage.md`, `docs/integrations.md`. [measured] `mise registry` |

Result [inference]: the profile change is the simpler approach. It needs no new tool and no image PR. Add zizmor only for an audit that jactionlint does not have. We did not compare the two rule lists.

## Ranks 7 to 10: Terraform plan and apply in CI

These depend on the CI plan and apply jobs. The owner chose them on 2026-12-12 ([repo] memory file `gpu-inference-plan-then-apply-after-merge.md`, research note [terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md)).

| Claim | Source |
|---|---|
| `prevent_destroy` makes Terraform reject a plan that destroys the resource. "This rule doesn't prevent Terraform from destroying the resource if you remove the resource configuration." | [primary] Terraform v1.17.x, `resource` block, `lifecycle` |
| `components/account/main.tf` has `prevent_destroy` only on `aws_s3_bucket.state`. The budget comes in a later PR. | [repo] |
| The JSON plan has `resource_changes`. Each change has `actions`, for example `["delete"]` or `["delete", "create"]` for a replace. | [primary] Terraform v1.17.x, internals, JSON format |
| conftest v0.71.1 (2026-10-06) tests structured data with Rego. A policy has `deny` rules. It reads JSON and YAML. | [primary] conftest README, `docs/options.md` |
| `terraform plan -detailed-exitcode`: 0 = no changes, 1 = error, 2 = changes. | [primary] Terraform v1.17.x, `plan` |
| A `check` block runs at the end of each plan and apply. A failed assert is a warning only. A nested `data` source in a `check` block reads the real resource after the apply. A `postcondition` blocks. | [primary] Terraform v1.17.x, `check` block and validate |
| Tests with no mock provider create real resources, and Terraform destroys them at the end of the test file. | [primary] Terraform v1.17.x, tests |
| `plan.md` Day 1 has a "Check:" line for each step, for example `get-public-access-block` shows 4 × `true`. The state bucket handoff used "A second `just tf-plan` shows no changes" as a check. | [repo] `code/gpu-inference/docs/plan.md`, `gpu-inference-phase1-state-bucket-2026-12-11.md` |
| An environment can have up to 6 required reviewers. "Prevent self-reviews" is an option. On the Free plan, required reviewers work only in public repos. A job gets the environment secrets only after the approval. | [primary] GitHub docs, "Deployments and environments" |
| A scheduled workflow runs on the latest commit of the default branch. In a public repo, GitHub turns it off after 60 days with no activity. | [primary] GitHub docs, "Events that trigger workflows", `schedule` |

Result [inference]:

- Rank 7: one Rego file with one `deny` rule. It fails when a change in `account` or `storage` has `delete` in `actions`. A real removal then needs a visible change of the policy, which rank 3 guards.
- Rank 8: after `terraform apply <planfile>`, run `terraform plan -detailed-exitcode` and require exit 0. Then run the "Check:" commands of `plan.md` as plain commands. Use `check` blocks only as a warning, because they do not fail the job.
- Rank 9: the owner approves the apply job. Do not turn on "prevent self-reviews", because the owner is the only reviewer.
- Rank 10: a daily scheduled run of `plan -detailed-exitcode` on the kept components. It needs the plan role. The daily components do not need it, because `down` deletes them each day.

## Ranks 12, 15 and 16

| Claim | Source |
|---|---|
| `core.hooksPath` points to `/run/sandbox/configs/git-hooks`, read-only, with `pre-commit` and `commit-msg` only. The agent cannot change it. | [repo] `.devcontainer/compose.yaml`, `.devcontainer/docs/security-controls.md`. [measured] `git config --show-origin core.hooksPath` |
| prek can install a `pre-push` hook. | [measured] `prek install --help` |
| `prek.toml` sets `default_stages = ["pre-commit"]`, so no hook runs at `pre-push` today. | [repo] `prek.toml` |
| A budget action applies an IAM policy or an SCP, or targets EC2 or RDS instances. It runs automatically or after a manual approval. | [primary] https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-controls.html |
| infracost now uses `infracost/cli`, with `infracost setup` for the login. v0.10.54 is of 2026-12-03. | [primary] infracost README, releases |
| The GPU nodes come from Karpenter, not from Terraform. | [repo] `code/gpu-inference/docs/plan.md`, Day 2 and 3 |
| `/eval-builder` tests which past bugs `/code-review` catches. | [primary] https://code.claude.com/docs/llms.txt (index line only) |

Result [inference]: infracost sees only the Terraform part. The large cost (GPU nodes, made by Karpenter) is outside its view. A budget action that stops EC2 instances fits the lab better. It extends the budget that `plan.md` already plans. The delay of budget data is **unverified**. Rank 16 has no primary source for agent behavior evals in this harness: **unverified**.

## Open questions

- The proxy refused these hosts (CONNECT 403): `developer.hashicorp.com`, `www.conftest.dev`, `www.infracost.io`, `docs.zizmor.sh`. We read the same projects from GitHub sources instead. We did not read the infracost price and login terms.
- Rank 1: we did not test a required review count of 0 with the API. We did not read whether repository rulesets are available on the Free plan for a public repo.
- Rank 7: trivy is in progress in another session. trivy can maybe also check a plan JSON with Rego (**unverified**). Choose one tool, not both.
- Rank 6: we did not compare the rules of zizmor with the `default` profile of jactionlint.
- Rank 3: the anchor of a `/path` rule in managed settings is not in the anchor table of the permissions doc. The bare file names above avoid that question.
- We did not test a control of this note in a live Claude Code session or in a CI run.
