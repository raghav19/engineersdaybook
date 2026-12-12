# Handoff: CI secrets that a branch push can read, and the move to OIDC

Written on 2026-12-12 at 22:00 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the PRs, the GitHub App settings, the repo secrets and the AWS roles.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md` and the workflows in `.github/workflows/`.
This continues [`harness-trivy-2026-12-12.md`](harness-trivy-2026-12-12.md).

## Goal

No long-lived secret in GitHub. A job on a branch gets nothing that the agent does not already have. A job on `main` gets short-lived credentials through workload identity federation. GitHub OIDC gives the job a signed ID card. A broker (AWS STS, or octo-sts) checks the card and gives a short-lived credential.

## State of the work

Merged on 2026-12-12:

| PR | Content |
|---|---|
| #652 | trivy in the agent image |
| #653 | The `SubagentStop` hook runs the same `prek-on-stop.sh` |
| #655 | The Stop hook checks only uncommitted files |
| #656 | The pin PRs and skills PRs come from the app `engineersdaybook-agent` in CI, not from `PIN_PR_TOKEN` |
| #657 | The prek hook `terraform_trivy` for `code/gpu-inference/`, with one `.trivyignore` (AWS-0132, AWS-0089) |

Open: #658, the read-only AWS role `sandbox-readonly` with a host timer (`.devcontainer/aws-creds.sh`). The owner tests it on the host first. The steps are in the PR body. Until it runs, the agent has no AWS credentials, and the AWS MCP tools fail with "Unable to verify your user identity".

## The problem

1. The agent app has Workflows read and write, so the agent can push a workflow file to any branch.
2. That workflow runs on the push. The agent writes its `on:` trigger, so it can run on every branch. The attack needs no PR.
3. A repo-level secret is available to every run on every branch. The `permissions:` block does not control secrets. So the run can read `BWS_ACCESS_TOKEN`.
4. With that token, the run reads every CI secret in Bitwarden: the GHCR token, both app keys and `PIN_PR_TOKEN`.

Review and prek do not stop this. The run starts on the push, before any review.

The `permissions:` block of a pushed workflow is a second, smaller risk. GitHub gives the `GITHUB_TOKEN` what the file asks for, and no setting caps it for a branch of the same repo. With it, a run can push to and delete branches other than `main`. It can also turn off a workflow, set a check, and push to a GHCR package that gives the repo Write. It cannot push to `main` (the ruleset) and cannot approve a PR. Most of this power the agent app already has.

## The model

| | Before the merge (PR or branch) | After the merge (`main`) |
|---|---|---|
| Who controls the code and the workflow | the agent | the owner, after review |
| Secrets | none | short-lived credentials from a broker |
| GHCR | `GITHUB_TOKEN` with `packages: write` and the package's Actions access | the same |
| GitHub token for pin PRs | none | Path A or Path B (see below) |
| AWS | later: a read-only plan role that trusts `pull_request` | `terraform apply`: a role that trusts the environment `lab-apply`, with the owner as the required reviewer |

Rules:

- Something that a PR job makes is agent output. `main` builds the deploy images again and makes the pins. `main` plans again before it applies. The PR plan is for review only.
- A broker trusts a card only for a claim that a branch job cannot get. Examples: `ref:refs/heads/main`, an environment with a `main` branch rule, or the exact workflow file on `main` (`job_workflow_ref`).
- A role that trusts `pull_request` or a branch gets no more power than `sandbox-readonly`.
- Use an environment only where the owner wants an approval click (`lab-apply`).

### Open choice: Path A or Path B for the GitHub token on `main`

| | Path A: AWS | Path B: octo-sts |
|---|---|---|
| Flow | OIDC → AWS STS → read the app key from AWS → sign the app JWT → token of `engineersdaybook-agent` | OIDC → octo-sts checks the trust file on `main` → token of the app Octo STS |
| Stored secret | the app key, in AWS | none |
| Bot name on pin PRs | `engineersdaybook-agent[bot]`, the same as the agent | `octo-sts[bot]`, different from the agent |
| Trust | AWS only | Chainguard. If its service or key leaks, an attacker gets tokens up to the permissions of the Octo STS app |

For Path A, the owner asked for a free store. SSM Parameter Store (standard `SecureString`, `aws/ssm` key) is free but has no resource policy. So each role that must not read it needs a deny. The other choices: Secrets Manager with a resource policy (about $0.40 a month), or an own KMS key (about $1 a month). The owner then asked about free providers and leaned to Path B. Not decided.

Before Path B, do these steps. Read the octo-sts README and the `octo-sts/action` inputs at a pinned version. Check the permissions that the Octo STS app asks for on install. Write a research note. The facts on octo-sts in this document come from memory.

## Decisions of the owner

| Topic | Choice |
|---|---|
| Secrets in GitHub | None. A broker gives short-lived credentials (workload identity federation) |
| Cloud | AWS over other clouds |
| Agent and workflows | The owner wants the agent to write workflows. Workflows stay on the agent app after the repo-level secret is gone |
| PR creation by Actions | "Allow GitHub Actions to create and approve pull requests" is off. The bots open PRs with an app token, so they do not need it |
| Branch deletion | No deletion ruleset. A deleted PR branch can be restored from the PR page. "Restrict deletions" is on in the ruleset of `main` |
| Images | Build and push on the PR to test. After the merge, `main` builds again and opens the pin PR, like `publish-sandbox-image` |
| Attestations | Not wanted |
| Sandbox token | `gh-app-token.sh` on the host stays. OIDC does not apply there: the host is not a GitHub runner |

## Next steps

1. **Owner: revoke `PIN_PR_TOKEN`.** No workflow uses it after #656. Delete the token on GitHub, then the Bitwarden secret.
2. **Owner: give the GHCR packages Actions access.** Package settings → Manage Actions access → add `raghav19/engineersdaybook`. Write for `engineersdaybook/sandbox-dev`, `gpu-inference/tools/config-builder` and the 7 `mcp-guardrails/*` packages. Read for `platform-pipeline`. Compare this list with the Packages page first.
3. **PR: GHCR with `GITHUB_TOKEN`** in `manifest-diff`, `gpu-inference-tools-publisher` and `publish-sandbox-image`. → check: each job pushes or pulls with no `sm-action` step for the GHCR token.
4. **PR: `tools-publisher` pins on `main`.** The PR job builds only. A `main` job builds again and opens the pin PR. → check: a tool PR merges, and the bot opens a pin PR that changes only `pins.json`.
5. **Owner: choose Path A or Path B.** Then one PR for it. → check: the pin PRs and skills PRs open with no Bitwarden step.
6. **Owner: delete the repo-level `BWS_ACCESS_TOKEN`.** Delete the GHCR token `a50e4877` and the `mcp-gh-local` secrets `fcf23478` and `cc8699e1` from the CI Bitwarden project. Keep the app `mcp-gh-local`: the local GitHub MCP of part 2 uses it. → check: Settings → Secrets and variables → Actions → Repository secrets is empty.
7. **Later:** narrow the token of `gh-app-token.sh` with a `permissions` body. Compare it with the app settings first.

Steps 3 and 4 change workflow files. The agent app needs Workflows when the agent pushes them. Until step 6, a pushed workflow can still read `BWS_ACCESS_TOKEN`. The owner chose to keep Workflows on and do steps 3 to 6 next. The other choice: turn Workflows off, and the owner pushes the workflow branches from the host.

## Not verified

- That the `permissions:` block overrides the repo default "read" for a branch of the same repo. From memory of the GitHub docs.
- That GHCR pulls in `manifest-diff` work with `packages: read` and the Actions access only.
- That the Write role on a package cannot delete versions.
- That `ReadOnlyAccess` has `ssm:Get*` but not `secretsmanager:GetSecretValue`. The check from the sandbox failed (no AWS credentials). The owner can run `aws iam get-policy-version` on the host.
- The SSM trap: a recursive `GetParametersByPath` on a parent path can return a parameter that a deny on its own path blocks. From memory of the AWS docs. If Path A uses SSM, deny `ssm:GetParametersByPath` on `*` for `sandbox-readonly` and test it.
- The octo-sts trust file fields (`subject`, `claim_pattern`), its `aud`, and the permissions of its app.
- The prices of Secrets Manager and KMS, and the free plans of other providers.

## Traps

- **The same bot name.** The agent and the CI bot are both `engineersdaybook-agent[bot]`. The agent can push to the bot's pin branch, and its commit looks like the bot's. A pin PR must have one commit that changes only `pins.json`. Path B or a second app stops this.
- **The revert trick.** A pushed workflow can build a bad image and pin it, and a second commit can undo the workflow change. The final diff then shows only a digest. That is why `main` builds the deploy images and plans again.
- **`pull_request_target` and `workflow_run`.** They run the workflow of `main` and pass a `main` branch rule. jactionlint `dangerous-triggers` finds them.
- **`SKIP=` in a command.** It starts the owner's skip prompt. In a worktree, run plain `prek run`.

## Research

- [`github-oidc-aws-trust-claims.md`](../research/github-oidc-aws-trust-claims.md): the `sub` formats and the claims that IAM can check, also `job_workflow_ref` and `environment`.
- [`github-actions-bot-commits-on-pull-requests.md`](../research/github-actions-bot-commits-on-pull-requests.md): a `GITHUB_TOKEN` commit makes a run that waits for approval.
- [`agent-github-app-identity.md`](../research/agent-github-app-identity.md): the agent app.
- [`terraform-saved-plan-oci-artifact.md`](../research/terraform-saved-plan-oci-artifact.md): the plan and apply roles.
- Owed: a note on octo-sts, before Path B.

## Worktrees for the owner to remove

Merged: `sandbox-trivy`, `sandbox-subagent-stop-hook`, `sandbox-stop-hook-uncommitted`, `ci-pin-prs-agent-app`, `gpu-inference-trivy-hook`. Open: `sandbox-aws-readonly-timer` (#658) and `docs-handoff-ci-secrets-oidc` (this PR).

## Suggested skills

- `research`: the octo-sts note. Do the Search section of `docs/agents/research-wiki.md` first.
- `pr`: for each PR body. Follow `docs/agents/pull-requests.md` step by step.
- `asd-ste100`: on all text before you finish.
