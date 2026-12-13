# Handoff: GPU inference lab, the names gate, the guard model and a verifier of the end state

Written on 2026-12-13 at 12:30 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs and the sandbox.
Read first: `AGENTS.md`, `code/gpu-inference/AGENTS.md`, `docs/agents/pull-requests.md` and the research note [`agent-harness-controls.md`](../../../../docs/research/agent-harness-controls.md), ranks 3, 7, 8 and 10.
The decisions and the traps of the earlier handoffs still apply, except where this document changes them.

## Goal

The owner wants hooks to enforce the rules of the Terraform work. A skill or an `AGENTS.md` only explains a rule. The next focus is one question of the owner:

> The agent can change the code and the tests until they pass. How does the harness prove that the Terraform makes the desired infrastructure? Is a hook the true verifier?

## State of the work

| PR | What | State |
|---|---|---|
| #667 | ADR 0017 (names from the project and the region code). `lib/hooks/check-names.py` checks each name in the plans of the mock tests. Its test is `lib/hooks/tests/check-names-test.py`, with its own prek hook `check-names-test` | Merged (`d00e72b`) |
| #668 | `on-create.sh` makes each folder of the nono profile, for example `~/.cache/uv` | Merged. Not active: the sandbox did not restart. `~/.cache/uv` does not exist |
| #669 | The proxy allows `developer.hashicorp.com` | Merged |
| #670, #671 | The Terraform MCP server, `registry` toolset only, and the image pin | Merged. Not checked in a running agent |
| #672 | Research note [`terraform-custom-conditions.md`](../../../../docs/research/terraform-custom-conditions.md) | Open. It can need an update to the guard table of #673 |
| #673 | Input validation in `components/account/variables.tf`, `tests/inputs.tftest.hcl` (5 `expect_failures` runs) and the section "Guards in the Terraform" in `code/gpu-inference/AGENTS.md` | Open. `terraform test`: 9 passed |

## Decisions of the owner in this session

| Topic | Choice |
|---|---|
| Names | ADR 0017. The region code (`use1`) in each regional name, never the full region. One AZ: `-az<N>`. So the region is never two times in a name |
| Name check | Always on, in the prek hook `terraform-test`. A component with no mock test fails |
| Script language | Plain Python, not complex bash or `jq`. Each Python hook runs with `uv run --script` (memory: `python-hooks-run-with-uv.md`) |
| Tests of a hook | A separate test file with its own prek hook. No self-test inside the hook |
| Format and characters | A `validation` block in `variables.tf`, near the code that makes the resource. Not in `check-names.py` |
| Guards | The table "Guards in the Terraform" of #673: `validation`, mock `assert`, `postcondition` on a list data source, `precondition` for a match (AMI architecture, AZ offerings), `check` block for a quota |
| AMI architecture | Add the precondition when the agent writes the access node. Decide the other conditions case by case |

## The open question: a verifier of the end state

The answer that the agent gave, not approved by the owner:

1. Yes, a hook is the true verifier. But it proves only what it reads. The desired state must exist as data that the agent does not write: a spec. The mock asserts are a spec today, but the agent writes them.
2. The pieces:
   - **Spec.** The owner writes it from the ADRs and the tables of `docs/`. For each component: the resources that must exist, their count, the key attributes, and "no `delete` in `account` and `storage`".
   - **Hook.** One script reads the plan JSON and compares it with the spec. `check-names.py` already reads the `test_plan` messages of `terraform test -json -verbose`, so this is the same pipe. In the CI plan job, the same script reads `terraform show -json tfplan`, a plan against the real AWS account.
   - **Lock.** Rank 3: managed `permissions.ask` rules for an edit of the spec, `lib/hooks/**`, `**/*.tftest.hcl` and `prek.toml`. In CI, run the hook script and the spec of the base branch (`git show "$BASE:<path>"`), not of the PR.
3. The live end state is a different check: after an apply, `terraform plan -detailed-exitcode` must exit 0, and the "Check:" lines of `docs/plan.md` run as commands (rank 8). A scheduled drift plan covers the kept components (rank 10).

Open choices for the owner:

- The spec format: YAML read by a Python script (the same as `check-names.py`), or Rego read by conftest (rank 7, an upstream tool).
- Where the spec lives: `components/<name>/spec.yaml`, or one file in `config/`.
- The order: the agent proposed rank 3 first (the lock), then the spec hook, then the CI plan job of [`gpu-inference-ci-plan-apply-2026-12-12.md`](gpu-inference-ci-plan-apply-2026-12-12.md).

## Next steps

| # | Work | Check |
|---|---|---|
| 1 | The owner chooses the spec format, the place and the order above | The owner answers |
| 2 | Rank 3: the `ask` rules in `.devcontainer/configs/managed-settings.json` and the base-branch prek step in `.github/workflows/checks.yaml` | A PR that removes a hook from `prek.toml` fails in CI. An edit of a `.tftest.hcl` file asks the owner |
| 3 | The spec hook for `account`, with a test file and its own prek hook | A copy of `main.tf` with no `prevent_destroy` fails the hook |
| 4 | After a sandbox restart: one PR that moves `check-names.py` and `check-names-test.py` to `uv run --script`, adds `uv` to the install list of `checks.yaml` and copies `runtimes.toml` | `uv run --script` works in the sandbox and in CI |
| 5 | After a sandbox restart: `/mcp` shows `terraform` connected. A registry search gets no 403 | The owner sees it |
| 6 | The owner decides the tflint socket fix for the git commit hook | A commit of a `.tf` file passes with no `TMPDIR` set |

## Not verified

- `on-create.sh` of #668 as a real `onCreateCommand`. The agent tested it only with a fake home folder.
- The Terraform MCP server in a running agent.
- `uv` in CI. `checks.yaml` does not install it.
- An `ask` rule on `Edit(...)` against each shell write. The research note says that Claude Code applies it to the shell writes that it can analyze. Other writes go around it. The base-branch run in CI is the part that the agent cannot go around.

## Traps

- **The tflint hook fails on a commit of a `.tf` file:** `bind: permission denied` in `/tmp/agent`. Commit with `TMPDIR=$PLUGIN_UNIX_SOCKET_DIR git commit`. This is not a hook skip.
- **nono allows only a folder that exists when the agent starts.** A new folder in the profile needs a restart after `on-create.sh` makes it.
- **A data source with a condition needs `override_data` in each test file.** A mock provider gives random values, so the condition fails in each run without it.
- **The STE lint of a commit message** fails on a synonym pair, for example two verbs for the same action. Use one word.
- **`expect_failures` is reliable with one object only.** Give each condition its own run.

## Research

- [`agent-harness-controls.md`](../../../../docs/research/agent-harness-controls.md): ranks 3, 7, 8 and 10.
- [`terraform-custom-conditions.md`](../../../../docs/research/terraform-custom-conditions.md) (in #672).
- [`terraform-mcp-server.md`](../../../../docs/research/terraform-mcp-server.md).
- [`tfctl-cli-agent-harness.md`](../../../../docs/research/tfctl-cli-agent-harness.md).

## Suggested skills

- `terraform-test`: the spec hook tests and the `expect_failures` runs.
- `update-config`: the `ask` rules in the managed settings.
- `writing-for-agents`: an edit of `AGENTS.md`.
- `pr`: for the PR body.
- `asd-ste100`: required before you finish a change.
