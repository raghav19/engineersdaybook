# Handoff: GPU inference lab, the owner merged the state bucket, choose the next Phase 1 PR

Written on 2026-12-11 at 21:10 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs, the workflow runs and the AWS account.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, the earlier handoff [`gpu-inference-phase1-review-2026-12-11.md`](gpu-inference-phase1-review-2026-12-11.md), [ADR 0015](../adr/0015-config-as-flat-data-and-one-folder-for-each-component.md) and [the plan](../plan.md).
The decisions, the names, the AWS facts and the traps of the earlier handoff still apply, except where this document changes them.

## Goal

The owner learns GPU orchestration and inference optimization by building. Phase 1 builds the VPC in code, with the kept parts that it needs. The owner wants small PRs, one concern in each PR.

## State of the work

- **Merged:**
  - PR #628 and PR #629: the repo shape, and `config-builder` as a pinned image.
  - PR #630 (`a6cb22f`): the state bucket and `terraform.just`. The PR body and its commits have the detail.
- **Open:** PR #631 (https://github.com/raghav19/engineersdaybook/pull/631). It holds only research notes, no code. The owner merges it.
- **On `main` in `code/gpu-inference/`:**
  - `components/account/`: the state bucket `gpu-inference-tfstate` only. It has versioning, noncurrent versions expire after 90 days, SSE-S3, the bucket public access block, "bucket owner enforced" and a TLS-only bucket policy.
  - `lib/workflow/terraform.just`: the recipes `tf-init`, `tf-validate`, `tf-plan`, `tf-apply`, `tf-destroy`.
  - `config/account.yaml`, `config/tags.yaml`.
  - `tools/config-builder/`: a copy for this project only. It accepts a map of plain values and uses typer.
  - `tools/pins.json`: the image pins. Only the bot writes it.
- **`.github/workflows/gpu-inference-tools-publisher.yaml`:**
  1. It builds and pushes each tool, then the pin job writes `tools/pins.json` in one commit.
  2. The commit uses a GitHub App token, from the App `mcp-gh-local`. The App key comes from Bitwarden: the workflow file has the secret UUIDs. The run of that commit starts with no approval prompt and skips its jobs.
  3. The owner checked this on PR #630.
- **AWS:** not known. The owner runs the bootstrap on the host after the merge (next steps, step 2). In this session the AWS MCP tool failed to authenticate, so the agent did not check the bucket.
- **Local branch `gpu-inference/storage-draft`** (commit `f1cdc2b`, not pushed): the first draft of `account` and `storage`, from before the owner cut PR #630 down. It has the account public access block, the 2 budgets, EBS encryption by default, the weights bucket, the ECR repos and the secret. Its conventions are old: no tags map, old recipe names, `config/regions/`. Use it as a source and do not merge it.

## Decisions of the owner in this session

These are not in ADR 0015 or the earlier handoff. Some are also in the agent memory.

| Topic | Choice |
|---|---|
| PR scope | One concern in each PR. PR #630 is only the Terraform pre-req: the state bucket and `terraform.just`. The budgets, the account public access block and EBS encryption move to a later PR |
| State | In S3 from the first apply. `just bootstrap` makes the empty bucket with `aws s3api create-bucket`, then an `import` block adopts it. This replaces the trap "run `terraform init -migrate-state`" of the earlier handoff |
| Tags | Always one map (`tags` in `config/tags.yaml`), in `default_tags` with `Component` merged in. `config-builder` accepts a map of plain values. A lower level replaces the whole map |
| Recipe names | `tf-init`, `tf-validate`, `tf-plan`, `tf-apply`, `tf-destroy` |
| Terraform | `required_version = "~> 1.17.0"` (1.17.3 was the latest on 2026-12-02). AWS provider `~> 6.0`, locked at 6.75.0 |
| Small CLIs | typer, not argparse |
| Workflow names | File `<project>-<purpose>.yaml`, `name: <project>/<purpose>`. No subfolders in `.github/workflows/` |
| Actions | Native GitHub tools over third-party actions (`gh api` over `git-auto-commit-action`). Pin by SHA, a version at least 2 weeks old |
| Image pins | `tools/pins.json`, written with `jq`. A change of only that file builds nothing, so a revert of a pin stays |
| Terraform plan flow | Plan on the PR, review, merge, then apply the reviewed plan by digest. Push the plan with `crane` to a private GHCR package. No CI plan job for now. The detail is in section 6 of [`terraform-saved-plan-oci-artifact.md`](../../../../docs/research/terraform-saved-plan-oci-artifact.md) |

## Next steps

1. **The owner merges PR #631.** → check: the notes are on `main`.
2. **The owner runs the bootstrap on the host** (Terraform 1.17.x is necessary):

   ```sh
   cd code/gpu-inference && just config us-east-1
   export AWS_PROFILE=admin
   cd components/account && just bootstrap
   ```

   → check: `aws s3api list-objects-v2 --bucket gpu-inference-tfstate --query 'Contents[].Key'` shows `us-east-1/account.tfstate`. A second `just tf-plan` shows no changes.
3. **Ask the owner which PR is next.** Do not choose alone. The choices:
   - **a. The plan flow.** `tf-plan` saves the plan. A recipe pushes the plan with `crane` to GHCR and prints the digest. A PR comment shows only the resource addresses and the actions. `tf-apply` takes the digest. AWS cost $0. The owner said to build it after PR #630. The steps are in sections 5 and 6 of the research note.
   - **b. The account guards and `storage`**, from `gpu-inference/storage-draft`. Change them to the new conventions. They are the account public access block, the 2 budgets, EBS encryption by default, the weights bucket, the ECR repos and the secret. Maybe 2 PRs: the account guards, then `storage`. The budget email stays in `TF_VAR_budget_email` on the host.
   - **c. The checks.** tflint and the `pre-commit-terraform` hooks in `prek.toml`, and a CI check workflow named after the convention. `prek.toml` exists at the repo root. No `.tflint.hcl` and no check workflow exist for this project.
   - **d. PR 3, `network`.** It comes after b, because the earlier handoff puts the kept parts first.

   The agent recommends a, then b, so that the first real resource after the state bucket already uses the reviewed-plan flow.
4. **For each PR:**
   1. Make a worktree from `main`.
   2. Show the code to the owner before any `plan` or `apply`.
   3. After the owner says "go", run `just tf-plan` and post the resource addresses and actions only.
   4. The owner merges, then applies.

## Open questions for the owner

1. The next PR: a, b, c or d (step 3).
2. A separate GitHub App only for the pins. Now `mcp-gh-local` also serves the local GitHub MCP, so its private key is in CI and on the host.
3. The open questions of the earlier handoff stay open.

## Not verified

- `terraform validate` and `terraform plan` of `components/account`. The sandbox did not run them in this session.
- The bootstrap on the host, and the import of the bucket.
- The "Verified" label of the bot commits. `git log` shows the committer GitHub (`web-flow`).
- The new `config-builder` image on the real `config/`, with Docker.

## Traps

- **A bot commit changes the branch.** After each push that changes `code/gpu-inference/tools/`, the bot adds a pin commit about 90 seconds later. Pull before you commit, or the push fails.
- **The `paths` filter of a `pull_request` run sees the full PR diff**, not the last commit. The loop guard on `github.actor` stops the loop, not the filter. Detail: [`github-actions-bot-commits-on-pull-requests.md`](../../../../docs/research/github-actions-bot-commits-on-pull-requests.md).
- **A `GITHUB_TOKEN` commit to a PR starts a run that waits for approval.** `code/github-actions-token-scope/docs/token-scope.md` still states the older rule, "no run". Tell the owner, and do not copy that doc.
- **`create-bucket` with no location works only in us-east-1.** The `bootstrap` recipe has a `shortcut:` comment for it.
- **`just --dry-run` does not run backticks**, so it shows `` `jq -r ...` `` and not the pin. Use `just --evaluate config_builder`.
- **ADR 0015 still describes the CI role and the `up` and `down` workflows.** They are not in Phase 1.
- **A saved plan holds the account ID in its ARNs, and secrets in plain text.** Never post a plan or its values in a PR. The repo is public.

## Sandbox traps

- Run git with `GIT_CONFIG_GLOBAL=/dev/null`. The sandbox has no `gh`. Use the GitHub MCP tools. The sandbox sets the git author to "agent". The squash merge shows the owner.
- The sandbox cannot see the Actions runs. Ask the owner for the run status, or watch the branch with `git ls-remote`.
- On a `403` for a public host, stop and ask the owner. Read [`docs/agents/sandbox-network.md`](../../../../docs/agents/sandbox-network.md).

## Suggested skills

- `aws-iam`, `aws-storage`, `aws-billing-and-cost-management`: for choice b (the bucket policies, the budgets).
- `aws-networking`: for choice d.
- `tdd`: start each component from a check that fails.
- `research`: before a new fact about crane, GHCR or Terraform. Check `docs/research/` first.
- `pr`: for the PR body.
- `asd-ste100`: required before you finish a change.
