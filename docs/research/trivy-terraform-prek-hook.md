# trivy as a prek hook for the Terraform of gpu-inference

Question: How do we add `trivy config` to the prek hooks of this repo, so that it scans `code/gpu-inference/` for security gaps? Which hook, which flags, which network hosts, which findings on `components/account/`, and how does an agent pair a fix with a `terraform test` assert?

Source: read on 2026-12-12. The pre-commit-terraform source at commit `b9e409b` (v1.109.5): `hooks/terraform_trivy.sh`, `hooks/_common.sh`, `.pre-commit-hooks.yaml`, `README.md`. The trivy docs and source at tag `v0.77.0`. The trivy-checks source at commit `671ed08f30d4`, the version that the `go.mod` of trivy v0.77.0 pins. The mise registry entry `registry/trivy.toml`. The aqua registry entry `pkgs/aquasecurity/trivy/registry.yaml`. The advisory GHSA-69fq-xp46-6x23. We did not run trivy: the sandbox cannot run a binary from the scratchpad.
Related: [terraform-lifecycle-verification](terraform-lifecycle-verification.md): trivy does not merge an override file, and `--skip-files` prevents the false findings.

Related: [prek-nested-projects](prek-nested-projects.md): how `common::per_dir_hook` makes one run for each folder.

Evidence tags: **[primary]** means the docs, source, registry metadata or release page of the project. **[repo]** means a file in this repo. **[inference]** means a conclusion from primary facts that we did not test.

Related: [prek-builtin-pattern-hooks](prek-builtin-pattern-hooks.md): the builtin hooks that check one regex in a file, next to these upstream hooks.

Related: [agentic-aiops-k3s](agentic-aiops-k3s.md) (the trivy supply-chain advisory), `docs/handoff/repo-checks-prek-ci-2026-12-11.md` (trivy as a next step).

## Answer

1. **Use the upstream hook `terraform_trivy` of pre-commit-terraform.** The repo already pins this repo at `b9e409b`. The hook runs `trivy conf <dir> --exit-code=1` once in each folder that has a changed `.tf` file. It finds `trivy` on the `PATH`, so mise gives it.
2. **No new proxy host.** Use `--skip-check-update`. Then trivy uses the checks that are built into the binary, and it does not download the checks bundle. Add `--skip-version-check` and `--disable-telemetry`, so that trivy does not call `check.trivy.dev`.
3. **Flags in `prek.toml`, no `trivy.yaml`.** Fail on all severities. Ignore a finding with an inline `#trivy:ignore:<long ID>` comment on the resource, with the reason on the line above.
4. **Two findings on `components/account/main.tf`** [inference from the check source]: `AWS-0132` (no customer managed KMS key, HIGH) and `AWS-0089` (no access logging, LOW). All other S3 checks pass, and the tests of today already pin most of them.
5. **Three PRs:** the image (`trivy` in `infra.toml`), the hook (`prek.toml` and `checks.yaml`), the fixes or ignores with their tests.

## 1. The upstream hook

| Claim | Source |
|---|---|
| The hook `terraform_trivy` has `entry: hooks/terraform_trivy.sh`, `language: script`, `require_serial: true` and `files: \.(tf\|tofu\|tfvars)$`. | [primary] https://github.com/antonbabenko/pre-commit-terraform/blob/b9e409b0fee34ee0eee7e6f6a407061f15032926/.pre-commit-hooks.yaml |
| The script calls `common::per_dir_hook`. For each folder, it runs `"$tool_path" conf "$(pwd)" --exit-code=1 "${args[@]}"` and returns the exit code of trivy. | [primary] https://github.com/antonbabenko/pre-commit-terraform/blob/b9e409b0fee34ee0eee7e6f6a407061f15032926/hooks/terraform_trivy.sh |
| `per_dir_hook` takes the unique folders of the changed files, does `pushd` into each folder, and runs the folders in parallel. The hook fails when one folder fails. | [primary] `hooks/_common.sh`, `common::per_dir_hook`, same commit |
| Without `--hook-config=--tool-version`, the hook uses `trivy` from the `PATH`. It stops with an error when `trivy` is not on the `PATH`. | [primary] `hooks/_common.sh`, `common::resolve_tool_path` |
| Each `--args=` value goes to trivy. `__GIT_WORKING_DIR__` in an `--args` value becomes the repo root. | [primary] `hooks/_common.sh`, `common::parse_cmdline`, and `README.md` |
| When the hook gets all the git files that match its default `files` pattern, it runs once on the repo root (`run_hook_on_whole_repo`). The compare uses `git ls-files`, so it ignores the `files` and `exclude` of `prek.toml`. | [primary] `hooks/_common.sh`, `common::is_hook_run_on_whole_repo` |
| Today 3 tracked `.tf` files sit in `.claude/skills/`, which the top-level `exclude` of `prek.toml` removes. So the whole-repo mode does not start today. | [repo] `git ls-files`, `prek.toml` |
| The default scan of `trivy config` uses all the misconfig scanners: `azure-arm`, `cloudformation`, `dockerfile`, `helm`, `kubernetes`, `terraform`, the plan scanners and `ansible`. `--misconfig-scanners` sets a smaller list. | [primary] https://github.com/aquasecurity/trivy/blob/v0.77.0/docs/guide/references/configuration/cli/trivy_config.md |

Result: the upstream hook fits the owner rules. It is upstream, the repo pins it already, and it needs no script of our own. Add `--misconfig-scanners=terraform`. Then a scan of the repo root (the whole-repo mode) scans only Terraform, and the YAML files of a component folder do not count.

A local `system` hook (`trivy config ... code/gpu-inference`, `pass_filenames = false`) also works. It scans all components on each change. The owner rule puts upstream first, so we do not recommend it.

The entry. Add it to the `hooks` list of the pre-commit-terraform block in `prek.toml`:

```toml
  # Scans the Terraform for security gaps. The flags: only the Terraform checks, the checks of the trivy binary (no download), no call to check.trivy.dev.
  # Docs: https://trivy.dev/latest/guide/scanner/misconfiguration/
  { id = "terraform_trivy", files = '^code/gpu-inference/.*\.tf$', args = ["--args=--misconfig-scanners=terraform", "--args=--skip-check-update", "--args=--skip-version-check", "--args=--disable-telemetry"] },
```

## 2. Network

| Claim | Source |
|---|---|
| A misconfiguration scan downloads the checks bundle, keeps it in the cache, and checks for a new bundle each 24 hours. | [primary] https://github.com/aquasecurity/trivy/blob/v0.77.0/docs/guide/scanner/misconfiguration/check/builtin.md |
| The default of `--checks-bundle-repository` is `mirror.gcr.io/aquasec/trivy-checks:2`. The bundle is also at `ghcr.io/aquasecurity/trivy-checks`. | [primary] `trivy_config.md` and `docs/guide/configuration/db.md`, tag `v0.77.0` |
| The registry hosts: `mirror.gcr.io` and `googlecode.l.googleusercontent.com` for Google, `ghcr.io` and `pkg-containers.githubusercontent.com` for GHCR. | [primary] `docs/guide/advanced/air-gap.md`, tag `v0.77.0` |
| The binary has the checks bundle of its build time. Trivy uses it when the download fails. | [primary] `builtin.md` and `air-gap.md` |
| With `--skip-check-update`, trivy uses the cached bundle. With no cache, `InitBuiltinChecks` returns an error, and the caller logs `Falling back to embedded checks` and goes on. | [primary] https://github.com/aquasecurity/trivy/blob/v0.77.0/pkg/commands/operation/operation.go and `pkg/commands/artifact/run.go` |
| trivy v0.77.0 builds in `github.com/aquasecurity/trivy-checks v1.12.2-0.20261130103318-671ed08f30d4`, from `checks.EmbeddedPolicyFileSystem`. | [primary] `go.mod` and `pkg/iac/rego/embed.go`, tag `v0.77.0` |
| The version check and the telemetry share one request to `check.trivy.dev`. To stop it, set both `--skip-version-check` and `--disable-telemetry`. The version check does not block the scan. | [primary] `docs/guide/advanced/air-gap.md` and `docs/guide/configuration/others.md` |
| Trivy downloads remote Terraform modules. `--tf-exclude-downloaded-modules` marks their findings as ignored. | [primary] `docs/guide/coverage/iac/terraform.md` |
| The proxy allows `ghcr.io` reads and `pkg-containers.githubusercontent.com`. It does not allow `mirror.gcr.io` or `check.trivy.dev`. It allows `registry.terraform.io` and reads on `github.com`. | [repo] `.devcontainer/policy/agent.yaml` |

Result: with the 3 flags, the scan needs no network in the sandbox and in CI. The checks then change only when the trivy pin changes, so a scan result changes only with a PR [inference]. A machine that has a cached bundle in `~/.cache/trivy` uses that bundle and can get other results [inference from `operation.go`]. Each scan without a cache prints one ERROR log line, `Falling back to embedded checks`. The exit code does not change.

Without `--skip-check-update`, the sandbox tries `mirror.gcr.io`, gets a 403 from the proxy, and uses the built-in checks. CI downloads the newest bundle, so a result can change without a code change [inference].

## 3. Configuration, severity and ignores

| Claim | Source |
|---|---|
| The precedence: CLI flags, then `TRIVY_*` environment variables, then the config file. Trivy reads `trivy.yaml` from the current folder. | [primary] `docs/guide/configuration/index.md`, tag `v0.77.0` |
| The hook does `pushd` into each component folder. So trivy reads `trivy.yaml` and `.trivyignore` from the component folder, not from the repo root. | [primary] `common::per_dir_hook`. [inference] for the effect |
| `--severity` removes the findings of the other severities before the exit code is set. `--severity HIGH,CRITICAL` fails only on HIGH and CRITICAL, and does not show LOW or MEDIUM. | [primary] `pkg/result/filter.go` (`filterMisconfigurations`) and `pkg/commands/artifact/run.go` (`r.Filter`, then `operation.Exit`) |
| Inline ignore: `#trivy:ignore:<rule>` on the line before the resource. The rule is the ID, the long ID or an alias, in any case. `:exp:yyyy-mm-dd` sets an end date. One line can hold more than one rule. | [primary] `docs/guide/scanner/misconfiguration/config/config.md`, tag `v0.77.0` |
| An inline ignore does not work for a check that fires because a resource is absent. Use `.trivyignore.yaml` for those. | [primary] same file |
| `.trivyignore` holds one ID for each line and applies to all scanned files. `.trivyignore.yaml` has `id`, `paths`, `expired_at` and `statement`. It is EXPERIMENTAL and needs `--ignorefile`. | [primary] `docs/guide/configuration/filtering.md`, tag `v0.77.0` |
| The checks now have IDs like `AWS-0089`, a long ID like `aws-s3-enable-logging`, and the old `AVD-AWS-0089` as an alias. | [primary] trivy-checks `checks/cloud/aws/s3/enable_logging.rego`, commit `671ed08` |

Result:

- **Flags, not `trivy.yaml`.** The flags sit in one place (`prek.toml`) and apply in each component folder. A `trivy.yaml` at the repo root has no effect in the per-folder mode, unless an `--args=--config=__GIT_WORKING_DIR__/trivy.yaml` points to it.
- **All severities fail.** The goal is "each finding is fixed or ignored with a reason". `--severity HIGH,CRITICAL` hides the LOW and MEDIUM findings, so nobody decides on them.
- **Inline ignores.** The ignore sits on the resource. It shows in the diff of that resource, and it covers only that resource. A `.trivyignore` covers all files of the folder, and the reviewer does not see it next to the code. Use the long ID: `aws-s3-enable-logging` is easier to read than `AWS-0089`.

## 4. Expected findings on `components/account/main.tf`

We did not run trivy. Each line comes from the check source at commit `671ed08` and the S3 adapter of trivy v0.77.0 (`pkg/iac/adapters/terraform/aws/s3/`).

| Check | Severity | Result | Why |
|---|---|---|---|
| `AWS-0132` `aws-s3-encryption-customer-key` | HIGH | **Fires** | The SSE rule has no `kms_master_key_id`. The check skips only a log bucket. |
| `AWS-0089` `aws-s3-enable-logging` | LOW | **Fires** | No `aws_s3_bucket_logging` and no log-delivery grant. |
| `AWS-0090` `aws-s3-enable-versioning` | MEDIUM | Passes | `aws_s3_bucket_versioning` has `status = "Enabled"`. Test `state_bucket_keeps_old_versions` pins it. |
| `AWS-0086`, `AWS-0087`, `AWS-0091`, `AWS-0093` (the 4 block settings) | HIGH | Pass | The public access block refers to the bucket, and all 4 settings are `true`. Test `state_bucket_is_not_public` pins them. |
| `AWS-0094` `aws-s3-specify-public-access-block` | LOW | Passes | The block exists. |
| `AWS-0092` `aws-s3-no-public-access-with-acl` | HIGH | Passes | No ACL, so the adapter uses `private`. The `BucketOwnerEnforced` assert stops each ACL. |
| `AWS-0320` `aws-s3-dns-compliant-name` | MEDIUM | Passes | The name has no dot. |
| `AWS-0088` `aws-s3-enable-bucket-encryption` | HIGH | Does not run | `deprecated: true`. Trivy skips deprecated checks without `--include-deprecated-checks`. |
| `AWS-0170`, `AWS-0171`, `AWS-0172` (MFA delete, object-level logging) | LOW | Do not run | Their only framework is `cis-aws-1.4`. A default scan runs only the checks of the `default` framework. [primary] `pkg/iac/rego/metadata.go`, `matchAnyFramework` |

Advice:

- **`AWS-0132`: ignore, with a reason.** `docs/plan.md` (Day 1) selects SSE-S3, and the test `state_bucket_is_encrypted` asserts `AES256`. That test already pins the decision. A customer managed key adds a key, a key policy and a monthly fee (price not checked). The owner can select the fix to learn KMS. Then change the test to assert `kms_master_key_id == aws_kms_key.state.arn` (with `command = apply`, because the ARN is known only after apply). The `storage` buckets get the same finding.
- **`AWS-0089`: ignore, with a reason.** Access logs need a second bucket. That bucket then needs its own ignore for `AWS-0089`, and SSE-KMS does not work for a log target bucket (the check text says so). One person uses this account.

The ignore for `AWS-0132` goes on the resource that trivy names in its output. The check reports on the encryption of the bucket, and the adapter takes that from `aws_s3_bucket_server_side_encryption_configuration.state`. So the comment probably goes on that resource, not on `aws_s3_bucket.state` [inference, not run]:

```hcl
# Ignore: docs/plan.md (Day 1) selects SSE-S3. The test state_bucket_is_encrypted pins AES256.
#trivy:ignore:aws-s3-encryption-customer-key
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
```

## 5. The image change

| Claim | Source |
|---|---|
| The mise registry maps `trivy` to `aqua:aquasecurity/trivy`, `version_order = "semver"`. | [primary] https://github.com/jdx/mise/blob/main/registry/trivy.toml |
| The aqua entry checks the sha256 of the release asset against `trivy_<version>_checksums.txt`, and checks a cosign bundle for that file. The identity is the release workflow of `aquasecurity/trivy` at the tag. | [primary] https://github.com/aquaproj/aqua-registry/blob/main/pkgs/aquasecurity/trivy/registry.yaml |
| trivy v0.77.0 came out on 2026-12-01. v0.76.2 came out on 2026-11-05. | [primary] GitHub releases API of `aquasecurity/trivy` |
| A bad v0.69.4 binary was on GitHub for about 3 hours on 2026-03-19. Since v0.69.3, the releases are immutable. | [primary] https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23 |
| The root command calls `SetCompletionCommandGroupID`, so it has the default cobra `completion` command. | [primary] `pkg/commands/app.go`, tag `v0.77.0` |
| `infra.toml` pins most tools to a minor version, with a comment line above (`tflint = "0.66"`). | [repo] `.devcontainer/agent/tools/infra.toml` |

The tool line in `infra.toml`, after `tflint`:

```toml
# Scans the Terraform for security gaps. The prek hook terraform_trivy runs it.
trivy = "0.77"
```

The completion line in `[hooks] postinstall` of the same file (`.devcontainer/AGENTS.md`, "Tool/completion coupling"):

```sh
trivy completion bash > "$dir/trivy"
```

The change in `.github/workflows/checks.yaml` (PR 2, with the hook):

```yaml
          install_args: prek gitleaks yamlfmt jactionlint shellcheck ruff ty jq terraform tflint trivy
```

## 6. The "fix and test" rule

Proposed text for the doc that `AGENTS.md` names for Terraform:

> When trivy finds a security gap, fix the code. Then add a `run` block to `tests/` of the component. Its assert must fail without the fix.
> To keep a finding, write `#trivy:ignore:<long ID>` on the line above the resource. Write the reason on the line above the ignore. Ask the owner first.
> Check: remove the fix. `terraform test` must fail. Put back the fix. `terraform test` must pass.

## 7. The next components

Checks of the `default` framework that the `storage` and `network` components can fire. We read the IDs and severities in trivy-checks at commit `671ed08`. We did not test which ones fire [inference].

| Component | Checks |
|---|---|
| `storage`, ECR | `AWS-0030` scan on push (HIGH), `AWS-0031` immutable tags (HIGH), `AWS-0033` customer managed key (LOW) |
| `storage`, weights bucket | `AWS-0132` (HIGH), `AWS-0089` (LOW), as for the state bucket |
| `network` | `AWS-0104` no public egress in a security group (CRITICAL), `AWS-0107` no public ingress (HIGH), `AWS-0164` no public IP on a subnet (HIGH), `AWS-0178` VPC flow logs (MEDIUM), `AWS-0099` and `AWS-0124` descriptions on groups and rules (LOW) |

## Open questions

- We did not run trivy. Run `trivy config --misconfig-scanners=terraform --skip-check-update code/gpu-inference/components/account` on the host. Check: 2 findings, `AWS-0132` and `AWS-0089`, exit code 1 with `--exit-code 1`.
- We did not test the place of an inline ignore. Check: with the 2 ignores, the scan gives exit code 0.
- We did not test if a comment line between the reason and the ignore line breaks the ignore. The docs show 2 ignore lines in a row.
- We did not check if trivy writes to `~/.cache/trivy` in the sandbox when it has no cache.
- We did not test the mise aqua backend for trivy in the image build or in `jdx/mise-action`, or its cosign check.
- We did not check the price of a KMS key.
