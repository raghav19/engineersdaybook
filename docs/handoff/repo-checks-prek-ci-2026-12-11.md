# Handoff: the prek checks run on each commit and in CI, add lychee next

Written on 2026-12-11 at 21:50 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs, the workflow runs and the pinned sandbox image.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md` (step 5 is new), `prek.toml` and `.github/workflows/checks.yaml`.
The GPU inference work of the same day has its own handoff: [`gpu-inference-phase1-state-bucket-2026-12-11.md`](../../code/gpu-inference/docs/handoff/gpu-inference-phase1-state-bucket-2026-12-11.md). Its next PR choice c (the checks) is now done.

## Goal

The owner wants a test-driven agent workflow with faster PRs. Each check is a prek hook. The same hooks run on each commit in the sandbox and on the changed files of each PR in CI. The agent runs them again before each push.

## State of the work

Merged on 2026-12-11:

| PR | Content |
|---|---|
| #633 | tflint in the sandbox image, and `TFLINT_PLUGIN_DIR` (`~/.cache/tflint-plugins`, writable for the agent) |
| #634 | The CI workflow `checks`: `prek run --from-ref <PR base> --to-ref HEAD`, with the tools of the sandbox tool lists. The pre-commit-terraform hooks `terraform_fmt`, `terraform_validate`, `terraform_tflint` for `code/gpu-inference/`, and `code/gpu-inference/.tflint.hcl` |
| #635 | The image pin with tflint |
| #636 | `AGENTS.md`: each commit passes the prek hooks. A skip needs the owner's yes. `pull-requests.md`: new step 5 runs the hooks on the branch before the push |
| #637 | The shellcheck hook |
| #638 | A gitleaks step in CI that scans the commits of the PR |
| #639 | lychee 0.24 in the sandbox tool list (`dev.toml`) |
| #640 | Research note [`mermaid-parse-check.md`](../research/mermaid-parse-check.md) |

After #639, `publish-sandbox-image` builds the image and opens a pin PR. At 21:50 UTC that pin PR was not open yet.

## Decisions of the owner

| Topic | Choice |
|---|---|
| Where lint runs | Only in the prek hooks and in CI. No lint recipe in a justfile. `tf-validate` stays the first step of `tf-plan` and `tf-apply` |
| Which hooks | Upstream hooks first (pre-commit-terraform). A local `system` hook only for a tool from the mise tool lists |
| Hook tools | Pinned in `.devcontainer/agent/tools/*.toml`. A new tool goes into the image first (one PR), then the hook (a second PR). Add the tool to `install_args` in `checks.yaml` too |
| gitleaks | The hook stays for the commit. The CI step scans the PR commits, because the hook scans only staged files and finds nothing in CI |
| Commit messages | No CI check. The agent's commits pass the local `ste-lint message` hook |
| Mermaid | No hook for now. The note in #640 has the options |
| trivy | Not now. It finds security gaps in Terraform (public bucket, no encryption, open security group). tflint finds code errors. Maybe before the `storage` and `network` PRs |
| lychee | From mise, not lychee's own hook: that hook installs with `curl …/main/install-from-binstall-release.sh \| bash`, an unpinned script |

## Next steps

1. **The owner merges the image pin PR of #639, then runs `just sandbox-restart` on the host.** → check: `lychee --version` prints 0.24.x in the sandbox.
2. **The lychee hook PR.** Branch from `main`.
   - In `prek.toml`, a local hook like the shellcheck hook: `id = "lychee"`, `language = "system"`, `entry = "lychee --offline --no-progress"`, `types = ["markdown"]`.
   - In `checks.yaml`, add `lychee` to `install_args`.
   - Run `prek run lychee --all-files` once, and list the broken links in the PR body. Do not fix them in the same PR.
   - → check: step 5 of `pull-requests.md` passes, and the `checks` run of the PR is green.
3. **Ask the owner about the plugin socket** (see "Traps"). Until the owner decides, `terraform_validate` and `terraform_tflint` fail for the agent. With #636, the agent then stops and asks on each `.tf` change.
4. **Optional, when the owner asks:**
   - pytest for `code/gpu-inference/tools/config-builder/`, with a hook
   - trivy
   - `checks` as a required status check in the branch protection of `main`.

## Not verified

- A green `checks` run. The sandbox cannot see the Actions runs. Ask the owner, or read the run of the next PR.
- `terraform_tflint` in the sandbox. The image with tflint came after this session started.
- lychee on the 231 Markdown files of the repo. nono does not let the agent run a binary from `/tmp/agent`, so the test waits for the image.
- The note in #640 says 75 fences, but its counts by type add up to 79 (46 + 29 + 4).

## Traps

- **The plugin socket.** nono lets the agent bind a unix socket only in `/tmp/agent/cc-socks`. The Terraform provider and the tflint AWS ruleset bind theirs in `TMPDIR`, so they fail: `listen unix /tmp/agent/plugin…: bind: permission denied`. `PLUGIN_UNIX_SOCKET_DIR=/tmp/agent/cc-socks` made `terraform validate` pass in a test. The fix is a new folder in `unix_socket_dir_bind` of `.devcontainer/configs/nono-agent.json`, plus `PLUGIN_UNIX_SOCKET_DIR` in `compose.yaml`. It widens what the agent can do, so the owner makes or approves it. The permission system blocked the agent from making it.
- **The permission system also blocks** an install of a third-party npm package by the agent. Ask the owner.
- **A hook that cannot run in the sandbox:** follow step 5 of `pull-requests.md`. Stop and ask. Commit with `SKIP=<hook>` only after the owner says yes, and name the hook in the PR body.
- **shellcheck:** 10 existing scripts have findings, mostly `SC2034`, in `code/mcp-sandbox/` and in old spikes in `docs/research/`. A PR that changes such a script fails until it fixes the finding.
- **`prek run --from-ref`** needs the base commit. `checks.yaml` checks out with `fetch-depth: 0`.

## Suggested skills

- `writing-for-agents`, then `asd-ste100`: for a change to `AGENTS.md` or `docs/agents/`.
- `pr`: for the PR body.
- `tdd`: for the pytest step.
- `research`: before a new tool. Check `docs/research/` first.
