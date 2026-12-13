# Handoff: GPU inference lab, the Terraform spec check with no adapter, and the keys of the .tf files

Written on 2026-12-13 at 21:10 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs and the sandbox.
Read first: `AGENTS.md`, `code/gpu-inference/AGENTS.md` (the section Controls), `docs/agents/specs.md`, `docs/agents/pull-requests.md` and the earlier handoff [`gpu-inference-harness-locked-spec-2026-12-13.md`](gpu-inference-harness-locked-spec-2026-12-13.md).
The decisions and the traps of the earlier handoffs still apply, except where this document changes them.

## Goal

Each value of a `spec.yaml` comes from an ADR, and a deterministic check proves that the code makes it. This session traced the merged `account` component back to its ADRs and closed the gaps. It also moved the Terraform check to the pattern of the SPIRE check: one checker for each type of code, with no adapter.

The next session: finish the open PRs, then run the next component (`storage`) through the harness.

## State of the work

| PR | What | State |
|---|---|---|
| #694 | ADR 0015: the 90-day expiry of noncurrent state versions, and `prevent_destroy` on each data resource of a kept component | Merged |
| #695 | `lib/hooks/check-spec/terraform.py` replaces `check-spec.py` and `adapters/terraform.py`. The spec has no `adapter` key | Merged |
| #697 | The checker reads `lifecycle` and the `terraform` block from the `.tf` files with `python-hcl2==8.2.0`. The `account` spec requires `prevent_destroy` on the state bucket and `use_lockfile` in the backend. Test cases are fixture folders in `lib/hooks/tests/check-spec-terraform/` | Open. Merged with `main` at `acefc17`. Waits for CI and the owner |
| docs PR with this handoff | `docs/agents/specs.md` and the Spec gate line of `code/gpu-inference/AGENTS.md` name the new checker and the `.tf` keys | Open. Merge it after #697 |

## Decisions of the owner in this session

| Topic | Choice |
|---|---|
| Order | ADR (why), then `spec.yaml` (what, as data), then Terraform (how). Each spec value traces to an ADR. A spec value with no decision gets one line in the ADR (#694) |
| Checker | One checker for each type of code, as `check-spec/spiffe.py`. It reads the output of its tool. No adapter (#695) |
| Keys of the `.tf` files | In the same spec and the same checker, not in a second hook. `lifecycle` under a resource, and an optional top-level `terraform` map. The names are the Terraform block names (#697) |
| State key | No spec key. `lib/workflow/terraform.just:17` sets `<region>/<component>.tfstate` for each component (ADR 0015) |
| Code style | Plain `for` and `if` steps, one message for each check. Test inputs are fixture files, one folder for each case (memory: `plain-commands-over-clever-one-liners.md`) |

## Next steps

| # | Work | Check |
|---|---|---|
| 1 | The owner merges #697 | CI `prek` is green on the head of #697 |
| 2 | The owner merges the docs PR | No doc names `check-spec.py` or `adapter: terraform` outside `docs/research/` and the handoffs |
| 3 | `storage`, PR 1: its `spec.yaml` and its tests. Each bucket, ECR repository and secret has `lifecycle.prevent_destroy: true` (ADR 0015). Add an ADR line first for each value with no decision | The owner approves. `domain-modeling` for an ADR change |
| 4 | `storage`, PR 2: the Terraform | `terraform-test.sh` passes. Note each point where the harness blocks the work. PR 1 can be red alone: an `expect_failures` run needs a variable that PR 2 adds, and an empty plan does not match the spec |
| 5 | Optional: move the 15 older cases of `check-spec-terraform-test.py` from Python dicts to fixture folders | The test passes, and a broken checker still fails |
| 6 | When a component uses a module: read `lifecycle` for module addresses (the `shortcut:` comment in `check-spec/terraform.py`) | A module resource with `prevent_destroy` passes |

## Not verified

- The CI run of #697 at `acefc17`, and the install of `python-hcl2` through `uv` in CI.
- That a `-backend-config` value wins over the same key in the `backend` block. The decision "no `key` in the spec" assumes it.
- `lib/workflow/` is not in the list of check files. An edit of `terraform.just` does not ask the owner, and no check compares the state key with ADR 0015.

## Traps

- **The output of `terraform test -json -verbose` for `account` is about 136 MB.** `/tmp` is a 512 MB tmpfs. Pipe it. A saved copy filled `/tmp`, and `terraform-test.sh` then failed with a `JSONDecodeError`.
- **A PR with a changed check file holds only check files** (CI step "check changes in their own pull request"). `docs/agents/specs.md` and `AGENTS.md` are not check files, so a doc change goes in its own PR.
- **The GitHub API refused a PR with a feature branch as its base.** Use `base: main` for a stacked PR, and name the parent PR in the body.
- **A squash merge of the parent PR conflicts with the stacked branch.** On `main`, each conflicted file was equal to the old parent commit, so the PR side was correct. Check this with `git show origin/main:<file>` against the old commit before you keep a side.
- **python-hcl2 8.x** keeps quotes on block names and adds `__is_block__` keys by default. Use `SerializationOptions(with_comments=False, explicit_blocks=False, strip_string_quotes=True)`. Each block is a list of maps.
- **`lifecycle` is a reserved Terraform name.** No provider attribute has it, so the checker can add it to the planned values with no clash.

## Research

- [`aws-vpc-eks-lab-facts.md`](../../../../docs/research/aws-vpc-eks-lab-facts.md): `use_lockfile` replaces the DynamoDB lock since Terraform 1.11.
- [`agent-harness-controls.md`](../../../../docs/research/agent-harness-controls.md): the ranks behind the spec and the lock.

## Suggested skills

- `terraform-test`: the mock tests and the `expect_failures` runs of `storage`.
- `domain-modeling`: an ADR line for a spec value with no decision.
- `pr`: the PR body.
- `writing-for-agents`: an edit of `docs/agents/specs.md` or `AGENTS.md`.
- `asd-ste100`: required before you finish a change.
