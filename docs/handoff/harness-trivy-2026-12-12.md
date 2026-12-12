# Handoff: the agent harness after the GitHub App identity, add trivy and the next controls

Written on 2026-12-12 at 17:55 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs, the ruleset of `main` and the running sandbox.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, `prek.toml`, `.devcontainer/configs/managed-settings.json` and `.github/workflows/checks.yaml`.
This continues [`repo-checks-prek-ci-2026-12-11.md`](repo-checks-prek-ci-2026-12-11.md).

## Goal

The owner wants a test-driven harness around the agent: a part that tells the agent that it is wrong, or stops it. `prek.toml` is the one rule book. The git commit hook, the Claude Code Stop hook and the CI workflow `checks` run the same hooks. The next session adds trivy for the Terraform of `code/gpu-inference/`, then the next controls of the harness note.

## State of the work

Merged on 2026-12-12:

| PR | Content |
|---|---|
| #644 | `terraform test` with `mock_provider` for `components/account` (`tests/state_bucket.tftest.hcl`), and the prek hook `terraform-test` (`lib/hooks/terraform-test.sh`) |
| #645 | Managed Claude Code hooks: a Stop hook runs prek on the changed files and blocks with exit 2. A PreToolUse hook asks the owner on `SKIP=` or `--no-verify`. Research: [`claude-code-hooks-for-checks.md`](../research/claude-code-hooks-for-checks.md) |
| #646 | tflint can install its plugin in the sandbox (`$HOME/.sigstore`, the TUF host, `PLUGIN_UNIX_SOCKET_DIR`). Shorter prek rules in `AGENTS.md` and step 5 of `pull-requests.md` |
| #647 | `.github/CODEOWNERS` with the owner for each file |
| #648 | The agent pushes and opens PRs as the GitHub App bot `engineersdaybook-agent[bot]`. Host script `.devcontainer/gh-app-token.sh`, a transient `systemd-run` timer in `init.sh`, and `ttl: 5m` in `policy/agent.yaml` |
| #649 | Research: [`agent-github-app-identity.md`](../research/agent-github-app-identity.md). It was the first PR of the bot. The owner approved it with no bypass |

GitHub settings (the owner set them on the host): a ruleset on `main` with the required check `prek` (GitHub Actions), strict, 1 approval, code owner review, last push approval, review threads resolved, no force push. "Require signed commits" is off. Unknown: if the owner added the "Repository admin, for pull requests only" bypass for the owner's own PRs.

This PR adds two research notes. Before, they were drafts:

- [`trivy-terraform-prek-hook.md`](../research/trivy-terraform-prek-hook.md): the hook, the flags, the expected findings and the 3 PRs.
- [`agent-harness-controls.md`](../research/agent-harness-controls.md): 16 controls, ranked. Its status line tells which ranks are done.

## Decisions of the owner

| Topic | Choice |
|---|---|
| Rule book | `prek.toml` only. The commit hook, the Stop hook and CI run it. `AGENTS.md` keeps one line on it (line 24) |
| When hooks run | On each commit and in CI, as a required check. No `pre-push` hook: the owner decided that the commit hook and the binding CI check are enough. Rank 12 of the harness note is rejected |
| Harness files | Claude hooks live in the managed settings (read-only mount, `allowManagedHooksOnly`). A change to `.devcontainer/` takes effect only after a merge and a sandbox restart |
| Flux and Kustomize manifests | `flux-schema validate`, not kubeconform. Add it on Day 2, when manifests exist |
| trivy | The upstream hook `terraform_trivy` of pre-commit-terraform. The flags go in `prek.toml`, with no `trivy.yaml`. Fail on all severities. An ignore is an inline `#trivy:ignore:<long ID>` comment on the resource, with the reason above it. Each fix gets a `terraform test` assert that fails without the fix |
| Code style | Short and readable. No long one-line `entry` in `prek.toml`: put a loop in a script in `lib/hooks/`. Short comments per `docs/agents/code-comments.md`. The owner asked for less code twice in #648 |
| Identity | The agent is `engineersdaybook-agent[bot]`. The owner reviews and approves each agent PR |

## Next steps

1. **trivy PR 1, the image.** Add `trivy = "0.77"` to `.devcontainer/agent/tools/infra.toml` and the completion line (`.devcontainer/AGENTS.md`). Check: the image builds, the pin PR merges, and `trivy --version` works in the sandbox after the restart.
2. **trivy PR 2, the hook.** Add the `terraform_trivy` entry of the note to `prek.toml`. Add `trivy` to `install_args` in `checks.yaml`. Check: run the hook on `components/account`. The note expects `AWS-0132` and `AWS-0089`. Also check that trivy can write its cache in the sandbox (see Traps).
3. **trivy PR 3, fixes or ignores.** Ask the owner about `AWS-0132` first: an ignore (SSE-S3 per `docs/plan.md`) or a KMS key (to learn KMS). Check for each fix: remove the fix, and `terraform test` fails. Put it back, and the test passes.
4. **Harness, rank 5.** Add `SubagentStop` with the same `prek-on-stop.sh` to `managed-settings.json`. Small, and it needs no new tool.
5. **Harness, rank 2.** A read-only AWS role for the sandbox, and `ask` rules for `terraform apply`, `destroy`, `state`, `import` and `aws … delete-*`. The sandbox uses the `admin` role now. Ask the owner first: this changes `just aws-creds` and IAM on the host.
6. **Harness, ranks 3, 4 and 6.** The harness-file guard (`ask` on `Edit(prek.toml)` and tests, and CI runs the base `prek.toml` too), golden tests for `config-builder`, and the `default` profile of jactionlint. Each is one PR.

## Open items from this session

- Not tested: a push more than 1 hour after the sandbox start. This proves the 30-minute timer and the proxy's 5-minute read of the token file. If a push fails with 401, run `journalctl --user -u sandbox-gh-app-token.service` on the host.
- `publish-sandbox-image` opens pin PRs with `PIN_PR_TOKEN`. That is probably the owner's token, so the owner cannot approve those PRs. A fix: the token of the CI app `mcp-gh-local`, with Pull requests RW. Not done.
- The agent app has Contents RW, Pull requests RW and Issues RW. Unknown: if the owner added Workflows RW. Without it, a push that changes `.github/workflows/` fails.
- iron-proxy has no GitHub App token source. An upstream issue would remove `gh-app-token.sh`. Not filed.
- Old worktrees of merged PRs: `gpu-inference-terraform-test`, `sandbox-stop-hook-prek`, `sandbox-tflint-gaps-agents-rules`, `github-codeowners`, `sandbox-agent-github-app`, `research-agent-github-app`. The owner removes them.

## Traps

- **nono and new folders.** nono allows only paths that exist when the agent starts. A grant for a missing folder does nothing. Make the folder in `lifecycle/on-create.sh` (see #646 for `$HOME/.sigstore`). trivy writes `~/.cache/trivy` by default. If nono blocks it, set `TRIVY_CACHE_DIR` to an allowed folder that exists before nono starts.
- **The proxy blocks doc hosts:** `developer.hashicorp.com`, `freedesktop.org`, `www.conftest.dev`, `docs.zizmor.sh`. Read the source on GitHub. A tool host goes into `policy/agent.yaml` by PR. Stop and ask the owner first (`docs/agents/sandbox-network.md`).
- **The Claude Code plugin socket.** In the sandbox, commit with `PLUGIN_UNIX_SOCKET_DIR=/tmp/agent/cc-socks` if the tflint hook cannot bind its socket. #646 sets it in nono for new sessions.
- **ste-lint message.** The commit message hook fails on a sentence of more than 25 words. Split the sentence. Do not skip the hook.
- **`get_me` is gone.** The remote GitHub MCP does not offer it for the app token. Step 2 of `pull-requests.md` uses `list_pull_requests` as the access check.
- **The owner's own PRs.** An author cannot approve their own PR. A PR that the owner opens needs the ruleset bypass, or the approvals lowered for one merge.

## Suggested skills

- `tdd`: for each trivy fix and each new control. Write the failing assert or check first.
- `pr`: for each PR body. Follow `docs/agents/pull-requests.md` step by step.
- `research`: only for a question that the two notes do not answer. Do the Search section of `docs/agents/research-wiki.md` first.
- `ponytail:ponytail-review`: before you ask the owner to review a harness PR.
- `writing-for-agents`: when you change `AGENTS.md` or a doc that it points to (for example the "fix and test" rule of the trivy note, section 6).
- `asd-ste100`: on all text before you finish.
