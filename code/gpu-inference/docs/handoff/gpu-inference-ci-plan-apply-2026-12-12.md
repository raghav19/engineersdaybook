# Handoff: GPU inference lab, Terraform plan and apply in CI, pinned in `pins.json`

Written on 2026-12-12 at 17:55 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs, the workflow runs and the AWS account.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, the earlier handoff [`gpu-inference-phase1-state-bucket-2026-12-11.md`](gpu-inference-phase1-state-bucket-2026-12-11.md) and the research note [`terraform-saved-plan-oci-artifact.md`](../../../../docs/research/terraform-saved-plan-oci-artifact.md).
The decisions and the traps of the earlier handoffs still apply, except where this document changes them.

## Goal

The owner wants every Terraform rollout of `code/gpu-inference/` to go through one path in CI. CI plans each change on the PR and pushes the plan to GHCR as an OCI artifact. A central pin file records the plan by digest. After the merge, CI applies exactly that plan from `main`.

## State of the work

- **Merged:** PR #643 (`6fb2633`). It moved `tools/pins.json` to `code/gpu-inference/pins.json`. The key is now `tools/config-builder`.
  - The pin job of `.github/workflows/gpu-inference-tools-publisher.yaml` writes the key `tools/<tool>`.
  - Two CI runs on PR #643 proved the new file. The bot commits were `167a302` and `521c84c`.
  - `code/gpu-inference/justfile` reads `."tools/config-builder"` from `pins.json`.
- **Not built:** the GitHub OIDC provider, the plan role, the apply role, the plan workflow, the apply workflow and the `lab-apply` environment.
- **AWS:** not known. The owner did not say if the bootstrap of the earlier handoff (step 2) ran. Check that `us-east-1/account.tfstate` is in `gpu-inference-tfstate`.
- **Since this session:** the agent pushes and opens PRs as `engineersdaybook-agent[bot]` (PR #648). The pin job of the tools workflow still uses the App `mcp-gh-local`.

## Decisions of the owner in this session

| Topic | Choice |
|---|---|
| Where Terraform runs | Plan and apply in CI. This replaces "no CI plan job" and choice a of the earlier handoff. It also brings the OIDC roles back into scope, which the Phase 1 review moved out |
| Merge model | Trunk. Merge to `main`, then apply from `main`, always |
| Order | One PR at a time, by hand. Merge, wait for the apply, then update the next PR. The GitHub merge queue does not fit: it plans a queued PR before CI applies the PR in front of it |
| What goes in git | Never the plan file. Only the reference `<repo>:<tag>@sha256:<digest>` |
| Pin file | One central `code/gpu-inference/pins.json` (the project root, not the repo root). The name stays `pins.json` |
| Keys | Flat, one line each, with a prefix for the kind: `tools/<name>` now, `plans/<region>/<component>` next, `manifests/<unit>` later |
| Who writes it | A bot on the PR, in its own commit, the same as the tool pins |
| Rollout trigger | A merge to `main` that changes a `plans/*` key starts the apply |
| Rollback | A revert PR. For Terraform, CI makes a new plan and a new pin. For a tool, CI builds again and pins again |
| Workflow style | A comment goes above the step, not in the `run` script. A long command has one argument on each line |

## Why the pin works for Terraform

- A saved plan works only once. After any apply, the state serial changes, and Terraform refuses the old plan as stale. So an old digest can never roll back. Source: section 1 of the research note.
- The pin is still an exact record. `git log -p code/gpu-inference/pins.json` shows each rollout: the commit on `main`, the source commit (the tag) and the plan digest.
- Git records what you intended to apply. The apply job and the Deployments page of `lab-apply` record the result. A failed apply leaves a pin that never applied.
- A revert of only a `plans/*` key fails safely: the source check fails, or Terraform says the plan is stale.

## The flow (agreed in outline, not built)

1. **Plan job** (`gpu-inference-plan.yaml`, on `pull_request`, one matrix entry for each changed component):
   1. Get the plan role with OIDC.
   2. `terraform plan -out=tfplan`. Write the output to a file, not to the log.
   3. Pack `tfplan`, `plan.txt`, `.terraform.lock.hcl` and `config.json`. Push with `crane append` to `ghcr.io/raghav19/gpu-inference/plans/us-east-1-<component>:<source-commit-12>`, private.
   4. Write the key `plans/us-east-1/<component>` in `pins.json` with the contents API. Skip a run where the last commit changed only `pins.json`.
   5. Post one PR comment with the resource addresses, the actions and the digest. No values.
2. **The owner reviews and merges.** Branch protection: the plan check must pass, and the branch must be up to date.
3. **Apply job** (`gpu-inference-apply.yaml`, on `push` to `main`, `paths: code/gpu-inference/pins.json`, `concurrency` for each component, no cancel, `environment: lab-apply`):
   1. Find the `plans/*` keys that changed against the earlier commit. A change of only `tools/*` keys applies nothing.
   2. Check `git diff --quiet <source-commit> HEAD -- components/<c> config clusters/<region>/cluster.yaml`. Stop if it is not empty.
   3. Pull the plan by digest, `terraform init`, `terraform apply tfplan`. Write the output to a file.

Registry layout:

```text
ghcr.io/raghav19/gpu-inference/
  tools/<name>        desired state, used again
  plans/<component>   single use, never valid after the next apply
  manifests/<unit>    desired state, from Day 3
```

## Next steps

| # | PR | Applied from | Check |
|---|---|---|---|
| 1 | Docs: ADR 0017 for this flow. Mark choice a of the earlier handoff as replaced. Say in ADR 0015 that `lab-apply` replaces the `up` and `down` chain for now, if the owner agrees | Docs only | The owner reviews the ADR |
| 2 | `account`: the GitHub OIDC provider, the plan role and the apply role | The host, one last time | A test run gets a session for each role |
| 3 | The plan workflow | CI | A no-op PR gets a pin and a comment. The public log shows no ARN |
| 4 | The apply workflow, the `lab-apply` environment, branch protection | CI | A harmless change (a tag) applies after the merge. A second run of the same pin fails as stale |

- The owner sets the branch protection and the environment reviewer in the GitHub settings. Give the steps.
- Each workflow PR is its own test: the change of the workflow file starts the workflow on the PR. The sandbox has no `act`.
- After PR 4, continue Phase 1: the account guards and `storage`, then `network`. Their first resources then go through this flow.

## Open questions for the owner

1. **The OIDC trust.** Decide before PR 2. The agent recommends this table. The claims are in [`github-oidc-aws-trust-claims.md`](../../../../docs/research/github-oidc-aws-trust-claims.md).

   | Role | `sub` | `ref` | `aud` |
   |---|---|---|---|
   | Plan | `repo:raghav19/engineersdaybook:pull_request` | none | `gpu-inference-ci` |
   | Apply | `repo:raghav19/engineersdaybook:environment:lab-apply` | `refs/heads/main` | `gpu-inference-ci` |

2. **A required reviewer on `lab-apply`.** The agent recommends yes. The owner cannot approve the own PR, so this is the only explicit "go".
3. **The bootstrap.** Did it run on the host? PR 2 depends on it.
4. **The permissions of the plan role.** Read for the refresh, read of the state object, and write and delete of the `.tflock` object. Check the scope after the first runs.

## Not verified

- A squash merge, and that the apply job can get the source commit (`refs/pull/<n>/head`).
- What GitHub does with a PR that has a conflict in `pins.json`. The `pull_request` run maybe does not start, because GitHub cannot make the merge ref.
- How `concurrency` treats two quick merges. GitHub keeps one pending run in a group and cancels an older pending run.
- That the GitHub merge queue is not available for a repo that a user owns.
- A `crane` push to and pull from a private GHCR package from Actions, with a plan inside.
- If `terraform init -backend=false` is enough before `apply <planfile>`.

## Traps

- **The workflow logs of a public repo are public.** Plan output and AWS errors hold ARNs with the account ID. Write the full output only into the private artifact. Print the addresses only. Step summaries are public too.
- **A bot commit changes the branch.** After each push that changes `tools/` or a workflow file that writes pins, the bot adds a pin commit. Pull before you commit.
- **The `paths` filter of a `pull_request` run sees the full PR diff**, not the last commit. A loop guard must stop the run of a pin-only commit. Detail: [`github-actions-bot-commits-on-pull-requests.md`](../../../../docs/research/github-actions-bot-commits-on-pull-requests.md).
- **Do not put a pin file in `components/<c>/`.** That folder is a plan input, so a pin commit there changes the input.
- **Do not restore an old state file to roll back.** It changes what Terraform believes, not what is in AWS.
- **A pull request from a fork gets no OIDC token and no package write**, so it gets no plan. That is correct.
- **ADR 0015 still describes the CI role and the `up` and `down` workflows** with `lab-up` and `lab-down`. This flow uses `lab-apply`.
- **The dated handoffs of 2026-12-11 still name `tools/pins.json`.** The file is now `code/gpu-inference/pins.json`.

## Research

- [`terraform-saved-plan-oci-artifact.md`](../../../../docs/research/terraform-saved-plan-oci-artifact.md): the saved plan, the `apply` checks, crane, tfaction and Atlantis.
- [`github-oidc-aws-trust-claims.md`](../../../../docs/research/github-oidc-aws-trust-claims.md): the trust claims for the two roles.
- [`github-actions-bot-commits-on-pull-requests.md`](../../../../docs/research/github-actions-bot-commits-on-pull-requests.md): bot commits on a PR and the runs they start.
- [`rendered-manifest-pattern.md`](../../../../docs/research/rendered-manifest-pattern.md): the pin and rollback model of the Flux artifacts in part 3.

## Suggested skills

- `aws-iam`: the OIDC provider and the trust policies of PR 2.
- `domain-modeling`: ADR 0017 in PR 1.
- `research`: before a new fact about GHCR, crane or GitHub Actions. Check `docs/research/` first.
- `pr`: for the PR body.
- `asd-ste100`: required before you finish a change.
