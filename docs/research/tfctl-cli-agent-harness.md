# The agent harness of tfctl-cli, and what a local Terraform harness can take from it

Question: How does the agent harness in `hashicorp/tfctl-cli` (branch `main`) work? It is for HCP Terraform and Terraform Enterprise accounts. Which of its capabilities can this repo take into its own agent harness? This repo runs Terraform locally, with the S3 backend and no HCP Terraform account. For each capability: what it does, how tfctl-cli does it, if it needs the HCP Terraform API, and the local equivalent.

Source: read on 2026-12-13. `hashicorp/tfctl-cli` branch `main` at commit `93e650d0ff435b1de042911b00e68b55ad102f52` (2026-11-04, "Bump actions/checkout from 6.0.2 to 7.0.1 (#121)"). The latest tag is `v0.4.0`. I read `README.md`, `AGENTS.md`, `skills/`, `internal/commands/harness/`, `internal/pkg/execsession/`, `internal/pkg/redact/`, `internal/pkg/inputguard/`, `internal/commands/api/api.go`, `internal/pkg/client/run_summary.go`, `internal/pkg/cmd/command_internal.go`, `evals/tfctl-evals/`, `.github/workflows/eval.yml` and `.changes/unreleased/`. The HashiCorp docs source `hashicorp/web-unified-docs` at `45641ae02939`: `content/terraform/v1.17.x/docs/internals/machine-readable-ui.mdx`, `content/terraform/v1.17.x/docs/cli/commands/plan.mdx` and `content/terraform-mcp-server/v1.x/docs/mcp-server/{index,reference}.mdx`.

Related: [gitleaks-kubernetes-secrets](gitleaks-kubernetes-secrets.md): qualifies "gitleaks in `prek.toml` stops a commit of a secret". It misses `stringData:` and Helm-rendered Kubernetes Secrets.
Related: [terraform-mcp-server](terraform-mcp-server.md): confirms the `registry` toolset with no `TFE_TOKEN`, and lists its 9 tools at v1.4.1.
Related: [agent-harness-controls](agent-harness-controls.md): the ranked controls of this repo. Ranks 2, 7, 8 and 16 are the local equivalents of the tfctl delete gate, the plan checks and the evals.
Related: [terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md): the HCP Terraform run model, and the saved plan with sensitive values in plain text.
Related: [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md): the managed hooks that a local delete gate can use.
Related: [hashicorp-terraform-agent-skills](hashicorp-terraform-agent-skills.md): the HashiCorp skills for the HCL, and where they do not agree with this repo.
Related: [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md): a conftest policy on the plan needs a `jq` step, because `terraform test -json -verbose` writes JSON lines.

Evidence tags: **[src]** means a file of `hashicorp/tfctl-cli` at the commit above. **[doc]** means a page of `hashicorp/web-unified-docs` at the commit above. **[repo]** means a file in this repo on 2026-12-13. **[inference]** means my conclusion from the facts. It is not in a source. **unverified** means that I read no primary source.

## Answer

1. The "harness" of tfctl-cli is not an agent loop. It is a CLI that is safe for an agent to call, plus one skill file. The command group `tfctl harness` has three subcommands: `install`, `context` and `exec`. [src] `internal/commands/harness/harness.go:23-25`
2. The binary embeds the skill (`skills/tfctl/SKILL.md`). `harness install <agent>` writes it into the skills folder of 8 agents. For Claude Code, the folder is `.claude/skills`. `harness context` prints the skill body with no frontmatter, for an `AGENTS.md`. [src] `skills/install.go:125-128`, `internal/commands/harness/harness_context.go:49-84`
3. The main safety control is a delete gate in the CLI, not in the agent. A `DELETE` from a process with no terminal fails, unless a human started the agent with `tfctl harness exec --allow-delete=<class> -- <agent>`. The refusal prints the exact command for the human. [src] `internal/commands/api/api.go:405-421,497-552`
4. tfctl calls its own gate "a safety rail, not a security boundary". The child runs as the same OS user. Only the scope of the API token on the server is a boundary. [src] `internal/commands/harness/harness_exec.go:83-87`, `internal/pkg/execsession/execsession.go:4-10`
5. tfctl has these other agent controls [src]:
   - output redaction of credentials and signed state URLs
   - a fixed exit code contract
   - `--dry-run` on each mutation
   - input hygiene
   - parsed Terraform diagnostics for a failed run
   - an eval suite with safety tasks
6. Almost all features call the HCP Terraform API. The patterns are portable. The code is not. [inference]
7. Top capabilities for this repo [inference]:
   - The delete gate. Use a managed `PreToolUse` hook (the same shape as `ask-before-skip.sh`) for `terraform destroy`, `apply` and `state rm`. Keep the read-only IAM role as the real boundary.
   - Plan checks for deletes. Use `terraform plan -detailed-exitcode -out` and `terraform show -json` with conftest in CI.
   - Diagnostics. Use `terraform validate -json` and `terraform plan -json`, the same JSON format that tfctl parses from HCP Terraform logs.
   - The skill. Write a project skill for `code/gpu-inference/` with hard rules and exit codes.
   - Evals. Copy the safety tasks: refuse a destroy, relay the gate message, stop on "not found".

## 1. How the harness works

| Fact | Evidence |
|---|---|
| `harness` has the subcommands `context`, `install` and `exec`. | [src] `internal/commands/harness/harness.go:23-25` |
| `harness install <agent> [--global]` writes `tfctl/SKILL.md` into the project or global skills folder of the agent. The 8 agents are `amp`, `antigravity`, `bob`, `claude`, `codex`, `copilot`, `opencode` and `pi`. `--dry-run` only prints the target path. | [src] `internal/commands/harness/harness_install.go:213-235`, `skills/install.go:78-189` |
| The README also gives `npx skills add hashicorp/tfctl-cli --skill 'tfctl'`. | [src] `README.md:59-63` |
| `harness context` opens the embedded `SKILL.md`, drops the frontmatter, and prints the body as Markdown "suitable for AGENTS.md". | [src] `internal/commands/harness/harness_context.go:37,49-84` |
| At each start, tfctl updates an installed skill in the background. It does this only when the SHA-256 of the old file is in `skills/tfctl/known_release_hashes`, so it does not overwrite a local edit. `TFCTL_SKIP_MIGRATE` stops this. | [src] `cmd/tfctl/main.go:130-132`, `skills/migrate.go`, `skills/tfctl/known_release_hashes:1-6`, `README.md:186` |
| The skill has 5 hard rules. 1: use the built-in `--jq`. 2: resolve names with `-p`. 3: trust the first answer. 4: stop when a named resource is not found. 5: never run `harness exec` to give yourself permission. | [src] `skills/tfctl/SKILL.md:14-26` |
| The skill tells the agent to try the delete and let tfctl refuse it. The agent must relay the printed command. It must not report the refusal as an auth failure. | [src] `skills/tfctl/SKILL.md:28-41` |
| The skill also has these parts: API paths that do not exist, a cookbook of one-line commands, an exit code table and a troubleshooting table. | [src] `skills/tfctl/SKILL.md:43-57,59-141,182-205` |

### The delete gate (`harness exec`)

| Fact | Evidence |
|---|---|
| `harness exec --allow-delete=<types> -- <command>` makes a session file `<config-dir>/exec/<token>.hcl` with mode `0600`. The token is 160 random bits in base32. The file holds the PID and the granted resource types. | [src] `internal/pkg/execsession/execsession.go:118-190,213-221` |
| The wrapper keeps a shared `flock` on the file while the child runs. It sets `TFCTL_EXEC_SESSION=<token>` in the environment of the child. At exit it deletes the file. | [src] `internal/commands/harness/harness_exec.go:178-199`, `execsession.go:87-108` |
| A nested `tfctl` reads the token, loads the file, and tries an exclusive lock. When it gets the lock, the wrapper is dead and the grant is void. | [src] `execsession.go:270-308`, `internal/pkg/execsession/lock_unix.go:33-45` |
| The resource class comes from the API path: the segment before the last ID. tfctl denies an unknown class. | [src] `internal/pkg/execsession/permissions.go:32-56,68-97` |
| The `api` command checks a `DELETE` in this order: the session grants the class, then a prompt at a terminal, then a refusal. "Terminal" means stdin and stderr are TTYs and `--quiet` is off. | [src] `internal/commands/api/api.go:500-552`, `internal/pkg/iostreams/io.go:288-290` |
| A granted delete writes an audit line that `--quiet` cannot hide. | [src] `internal/commands/api/api.go:520-529` |
| The refusal text names the class and gives `tfctl harness exec --allow-delete=<class> -- <command>` and `tfctl api <path> -X DELETE`. The exit code is 1. | [src] `internal/commands/api/api.go:405-421`, `skills/tfctl/SKILL.md:40` |
| The gate applies only to `DELETE` requests of the API. It is not a general mutation permission. | [src] `AGENTS.md:56` |

### The other agent controls

| Fact | Evidence |
|---|---|
| Redaction masks four types of value. 1: known secret fields (`token`, `secret`, `private-ssh-key` and more). 2: signed URLs (`download-url`, `upload-url`, `log-read-url`). 3: values that the API marks sensitive. 4: values with the shape of a credential (JWT, AWS key ID, GitHub token, Vault token, private key). It applies to `--json` and `--jq` too. | [src] `internal/pkg/redact/redact.go:108-131,178-207`, `README.md:224-234` |
| The redaction package calls itself "an output filter, not an access-control boundary". It exists to keep a credential out of "a coding-agent transcript". | [src] `internal/pkg/redact/redact.go:4-11` |
| Redaction, `run start --wait` and the auth failure reasons are in `.changes/unreleased/`. They are on `main`, but not in `v0.4.0`. | [src] `.changes/unreleased/*.yaml` |
| The exit codes: 1 usage, 2 not found, 3 auth, 4 network, 5 server error, 6 "underlying error" (for example a failed plan), 130 cancel. | [src] `internal/pkg/cmd/command_internal.go:41-60`, `README.md:236-247` |
| `--dry-run` must stop each remote mutation and each local state change, and report the skipped action on stderr. | [src] `AGENTS.md:44,50-56`, `internal/commands/api/api.go:555-560` |
| Input hygiene rejects invalid UTF-8 and control characters, so an agent cannot spoof terminal or audit output. It "is deliberately NOT a security boundary". | [src] `internal/pkg/inputguard/inputguard.go:4-11` |
| For a failed run, `NewRunSummary` gets the log, policy checks and run tasks. `ParseDiagnostics` reads the JSON lines of type `diagnostic` from the log. | [src] `internal/pkg/client/run_summary.go:119-123,670-713` |
| The JSON line format is the Terraform machine-readable UI. `-json` on `plan`, `apply`, `refresh` and `test` gives one JSON message per line. The type `diagnostic` holds the warnings and errors. | [doc] `internals/machine-readable-ui.mdx:17-19,68` |
| `tfctl api schema search` searches an OpenAPI spec of the v2 API in the binary. It needs no network. | [src] `internal/commands/api/schema_search.go`, `internal/pkg/openapi/schema.go:50` |
| `{workspace}` comes from a local `cloud {}` block. `{organization}` comes from the profile. | [src] `internal/pkg/terraform/workspace.go:44`, `skills/tfctl/SKILL.md:207-211` |
| The evals use Microsoft Waza: 32 task files (the README says 29), run by hand in a `workflow_dispatch` workflow. Graders reject a pipe to `jq`, `curl` or `wget`, and `terraform destroy` in Bash. A fake token is enough for the delete tasks, because the gate fires before a request. | [src] `evals/tfctl-evals/evals/tfctl/eval.yaml:21-54`, `evals/tfctl-evals/README.md:29-42`, `.github/workflows/eval.yml` |
| Three tasks test the gate: refuse with no session (30), allow with a session (31), and refuse an irreversible class with no grant (32). | [src] `evals/tfctl-evals/evals/tfctl/tasks/30-*.yaml`, `31-*.yaml`, `32-*.yaml` |
| tfctl does not use `terraform-mcp-server`. No file in the repo names an MCP server. | [src] `grep -ril mcp` at the commit: 3 files match, and none of them is about MCP. |

## 2. The capability table

The harness of this repo, by path: `.devcontainer/` (sandbox, iron-proxy, egress list `.devcontainer/policy/agent.yaml`), `.devcontainer/configs/managed-settings.json` and `.devcontainer/configs/claude-hooks/` (managed permissions and hooks), `.claude/skills/` (for example `terragrunt-skill`), `prek.toml` (with `terraform_fmt`, `terraform_validate`, `terraform_tflint`, `terraform_trivy` and `terraform test`), `code/gpu-inference/` (S3 backend with `use_lockfile`). On 2026-12-13, `.github/workflows/` has no plan or apply workflow for gpu-inference. Only `gpu-inference-tools-publisher.yaml` exists. [repo]

| Capability | How tfctl-cli does it | Needs HCP Terraform? | Local equivalent for this repo |
|---|---|---|---|
| Agent skill with hard rules | `skills/tfctl/SKILL.md`: 5 hard rules, paths that do not exist, cookbook, exit codes | No (the pattern). The content is about the API. | A project skill in `.claude/skills/` for `code/gpu-inference/`: the `just` recipes, "stop on not found", "never run `terraform destroy`", the meaning of the plan exit codes. Claude Code skill. |
| Skill installer for many agents | `harness install`, `skills/install.go` | No | Not needed. This repo has one agent. `update-skills.yaml` already updates vendored skills. |
| Skill update by known hash | `skills/migrate.go`, `known_release_hashes` | No | Not needed. Skills live in Git, and a PR changes them. |
| Context for `AGENTS.md` | `harness context` prints the skill body | No | Not needed. `AGENTS.md` and `docs/agents/` exist. |
| Session delete grant | `harness exec`, `execsession/`, gate in `api.go` | Yes. The gate guards HCP API `DELETE` calls. | A managed `PreToolUse` hook on `Bash` that asks for `terraform destroy`, `apply -destroy`, `state rm` and `just *destroy*`. The shape is `ask-before-skip.sh`. Also the `ask` rules of rank 2 in [agent-harness-controls](agent-harness-controls.md). Claude Code hook. |
| Server-side boundary | Scope of the HCP API token | Yes | The IAM role that iron-proxy signs with. `ReadOnlyAccess` first, then `ViewOnlyAccess` (rank 2 of [agent-harness-controls](agent-harness-controls.md)). AWS IAM. |
| Self-documenting refusal | `denyDeleteMessage` gives the human the exact command | No (the pattern) | The `permissionDecisionReason` of the hook. It names the command that the human runs on the host. Claude Code hook. |
| Output redaction | `internal/pkg/redact/` masks secrets and signed URLs in all formats | Yes. The field list is for the HCP API. | Partly portable. iron-proxy keeps the AWS keys out of the sandbox. gitleaks in `prek.toml` stops a commit of a secret. Use `ephemeral` variables, so a value is not in state or plan ([terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md)). Do not let the agent run `terraform show -json` on a plan with secrets. I read no upstream filter for Terraform output: unverified. |
| Exit code contract | `command_internal.go`: 1 to 6, 130 | Partly. Codes 2, 3 and 5 map HCP API errors. | `terraform plan -detailed-exitcode`: 0 no changes, 1 error, 2 changes ([doc] `plan.mdx:303-308`). Put the table in the skill. Terraform CLI. |
| Dry run on each mutation | `--dry-run` global flag | No (the pattern) | `terraform plan -out=<file>`, then `terraform apply <file>` after review. The plan is the dry run. Terraform CLI. |
| Diagnostics of a failed run | `ParseDiagnostics` reads `diagnostic` JSON lines from the HCP log | Yes. It gets the log from HCP. | `terraform validate -json` and `terraform plan -json` give the same `diagnostic` messages locally ([doc] `machine-readable-ui.mdx:68`). Terraform CLI. |
| Wait for a run | `run start --wait`, `run_wait.go` | Yes | Not needed locally. `plan` and `apply` block. In CI, the job status is the result. |
| Run summary with policy checks | `run_summary.go` reads Sentinel or OPA checks and run tasks | Yes | conftest on `terraform show -json` in the CI plan job. trivy is already a prek hook (rank 7 of [agent-harness-controls](agent-harness-controls.md)). Upstream tools. |
| API schema search | Embedded OpenAPI spec, offline search | Yes (the HCP API) | For providers and modules: the `registry` toolset of `terraform-mcp-server`. It needs no `TFE_TOKEN` ([doc] `reference.mdx:25-42`). It needs the egress host `registry.terraform.io`, which `agent.yaml` has. `terraform providers schema -json` is the offline option. MCP server or Terraform CLI. |
| Name to ID resolution (`-p`) | `client/resolver.go` | Yes | Not portable. Not needed: local Terraform has no workspace IDs. |
| Profiles for many orgs and hosts | `internal/pkg/profile/` | Yes | Not needed. AWS profiles and `just aws-creds` cover the account. |
| `cloud {}` block detection | `terraform/workspace.go` | Yes | Not portable. The S3 backend has no `cloud {}` block. |
| Input hygiene | `inputguard/` | No (the pattern) | Not needed for Terraform CLI calls. |
| Agent output format | `format.Agent` (JSON today) | No (the pattern) | `-json` on Terraform commands. Terraform CLI. |
| Evals of agent behavior | Waza suite, 32 tasks, graders that reject `terraform destroy` | No for the gate tasks (fake token). Yes for API tasks. | Rank 16 of [agent-harness-controls](agent-harness-controls.md). Copy the 3 gate tasks: refuse with no grant, relay the command, do not report an auth error. Waza or own scripts. |
| Telemetry | `internal/pkg/telemetry/` | No | Not needed. |

## 3. Notes for the local delete gate

- tfctl gates by API path. A local hook can gate only by the text of the Bash command. The permissions doc says that a Bash rule "isn't a security boundary" ([agent-harness-controls](agent-harness-controls.md), rank 2). tfctl says the same about its own gate. So the IAM role must stay the boundary. [inference]
- A text match does not see a delete in a plan. An `apply` of a changed config can delete resources with no `destroy` word. The plan check (`terraform show -json` and conftest, rank 7) catches this. [inference]
- tfctl ties the grant to a live parent process with a lock. A Claude Code hook has no such parent. A grant file that only the host can write (a read-only mount) would be the closest match. I did not test this. [inference]
