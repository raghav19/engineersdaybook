# Handoff: GPU inference lab, simpler spec gate scripts, and a mock end state for review

Written on 2026-12-25 at 08:10 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs and the sandbox.
Read first: `AGENTS.md`, `code/gpu-inference/AGENTS.md`, `docs/agents/specs.md`, `docs/agents/pull-requests.md` and the research note [`terraform-module-minimal-validators`](../../../../docs/research/terraform-module-minimal-validators.md).

## Goal

The owner reviews the end state of a module before the code exists. Then a deterministic check proves that the code makes exactly that end state. The next session adds a mock end state to the phase 2 review.

## State of the work

| PR | What | State |
|---|---|---|
| #793 | `spec-validate.sh`: no lock file copy. `code-validate.sh`: one text run of `terraform test` and one `grep` for "No changes", no `jq`. Both scripts set `TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=true` | Open. CI `prek` passed. Waits for the owner review |
| This PR | This handoff and the research note `terraform-module-minimal-validators` | Open |

## How the spec gate works now

- Phase 2: the owner approves `spec.yaml`, `variables.tf`, `inputs.tfvars` and `prek.toml` of the module (`docs/agents/specs.md`). `spec-validate.sh` converts `spec.yaml` to `.spec-check/spec/spec.tf.json` with `yq`, copies `variables.tf`, and runs `terraform validate`.
- Phase 3: the agent writes `main.tf`. `code-validate.sh` runs `lib/hooks/spec-vs-code.tftest.hcl` with `mock_provider "aws" {}`:
  - run `spec`: a mock apply of the spec into the in-memory state `end_state`.
  - run `code`: a plan of `main.tf` against `end_state`. The check passes only when the plan says "No changes. Your infrastructure matches the configuration.".
- No run uses AWS credentials. The real plan is the CI plan job after the merge.

## Decisions of the owner in this session

| Topic | Choice |
|---|---|
| Spec format | Keep `spec.yaml`. A YAML review of the full end state is easy. The duplication with `main.tf` is the cost of the exact match |
| Exact match | Keep `code-validate`. The owner said that the check of `main.tf` against the approved spec is necessary |
| Test file as the spec (asserts in a `.tftest.hcl`) | Rejected. It checks only the listed rules, and it does not check the spec against the provider schema before the code exists |
| HCL spec in a `spec/` folder | Rejected. The spec and the code are both HCL, and the duplication is easier to see |
| Convert `main.tf` back to YAML and compare | Rejected. It compares text, not values, and it needs custom normalization code |
| A hook that forces the Terraform MCP call | Not added. `terraform validate` and `terraform test` check the outcome against the provider schema. The MCP server stays a drafting aid |
| bats tests of the two scripts | The owner wants them retired, because they took 10 minutes. After #793 they take 16 s. The owner did not say yes to the retirement after that change |
| Next design | A mock end state in the phase 2 review. Do it in a separate session |

## Next steps

1. Merge #793 and this PR.
2. Prototype the mock end state in a scratch copy of `modules/storage/s3/`. Show the owner the output before a PR.
   - A mock data file next to the spec, with the computed values that the owner reviews, for example the bucket ARN. Check first if `mock_provider` can load `.tfmock.hcl` files from a folder (`source` argument), and cite the Terraform docs.
   - `spec-validate.sh`: a mock apply of the spec alone, with the mock data. It prints the end state for the review. `terraform test` has no option to select one run, only `-filter` for a test file. So phase 2 needs its own test file with only run `spec`.
   - `code-validate.sh`: the same mock data in both runs.
   - Without mock data, the mock gives random values, for example `arn = "skrald9t"`. That is why the review needs the mock data.
3. Ask the owner if the bats tests go, then remove `lib/hooks/tests/*.bats` and the hooks `spec-validate-test` and `code-validate-test` of `code/gpu-inference/prek.toml`, or keep them.
4. Update `docs/agents/specs.md`: the mock data file is part of the phase 2 contract.

## Other open items

- `.gitignore`: add `code/gpu-inference/lib/hooks/tests/tmp.*/`. The bats tests make their temp folders in the repo, because `/tmp` is `noexec`.
- If the bats tests stay: move their two hooks to a new `code/gpu-inference/lib/hooks/prek.toml`, so the spec gate has its own prek project.
- The second `terraform_tflint` run of `modules/storage/s3/prek.toml` (with `inputs.tfvars`) can be redundant. See the research note.
- The sandbox clone does not get the new commits of `main` when the container starts again. The fix proposal: `git fetch` and `git merge --ff-only` of `main` in `postStartCommand` of `.devcontainer/devcontainer.json`. Not started.

## Not checked

- The phase 2 failure "Reference to undeclared resource" of a test file before the code exists (from the research note, not run).
- The `source` argument of `mock_provider` for `.tfmock.hcl` files.
- If the variable `TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE` has an effect in CI. CI can have no plugin cache.

## Traps

- `terraform init` with no lock file ignores `TF_PLUGIN_CACHE_DIR` and downloads the provider: 43 s for each init. The module lock files are in `.gitignore`.
- `terraform test` exits 0 also when the plan of run `code` has changes. Read the output.
- Do not end a turn while a `git commit` runs in the background. The Stop hook `commit-on-stop.py` runs `git add -A`, stages the bats temp folders, and breaks the commit.
- The hook `deny-delete.sh` matches text in a heredoc, for example `terraform test -json` in a PR body. Write such text with the Write tool.

## Suggested skills

- `domain-modeling`: the ADR of the mock end state.
- `terraform-test`: the mock data and the test files.
- `pr`: the PR bodies.
- `asd-ste100`: all text.
