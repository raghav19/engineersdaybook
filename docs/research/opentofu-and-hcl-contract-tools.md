# OpenTofu, and open-source tools that check a Terraform plan or HCL against a contract

Question: Can OpenTofu replace Terraform in `code/gpu-inference/`, and does it add a test or policy feature for the spec check? Which open-source tools, other than conftest (Rego) and CUE, check a plan JSON or HCL against a small declarative contract, offline, with no paid account? Which smallest set of upstream tools keeps the six rules of the spec check with no custom recursive code?

Source: read on 2026-12-14. `opentofu/opentofu` at tag `v1.13.11` (docs in `website/docs/`, source in `internal/`) and the RFCs at commit `7c24973048c7`. Issues opentofu#370 and opentofu#4776. `kyverno/kyverno` at `v1.20.0`. `kyverno/chainsaw` at `v0.2.15`. `kyverno/kyverno-json` at `5c6a65aaede3` and the pinned commit `b294ee72a2bf`. `terraform-linters/tflint` at `v0.66.0`. `Checkmarx/kics` at `v2.2.3`. `gruntwork-io/terratest` at `main`. `mikefarah/yq` release notes. `google/cel-spec` `doc/langdef.md` at `master`. `cncf/landscape` `landscape.yml` at `master` (2026-12-14). Spikes in the agent sandbox used Terraform v1.17.3, OpenTofu v1.13.11, Chainsaw v0.2.15, Kyverno CLI v1.20.0, yq v4.54.3 and jq 1.8. They ran on a copy of `code/gpu-inference/components/account`, with `mock_provider` only.
Related: [terraform-name-check-tools](terraform-name-check-tools.md): tflint stays out for custom rules, but its AWS plugin has about 850 generated AWS name and value rules. With a var file, they check the spec and the code.
Related: [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md): that note did not rate OpenTofu, Kyverno, Chainsaw, KICS, tflint and terratest. This note rates them. A Chainsaw assertion tree keeps rules 1 to 5 with no Rego.
Related: [kubernetes-manifest-harness](kubernetes-manifest-harness.md): proposes the Chainsaw assertion tree as the spec-vs-manifest check for Kubernetes, on the rendered manifests and on the live objects.
Related: [terraform-custom-conditions](terraform-custom-conditions.md): OpenTofu has the same custom conditions and no policy engine of its own.
Related: [hashicorp-terraform-agent-skills](hashicorp-terraform-agent-skills.md): OpenTofu supports `mock_provider` and `override_resource`, but `tofu test` crashes on the `import` block of the `account` mock tests.
Related: [terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md): its OpenTofu facts (OCI getter, state encryption) came from an earlier commit. This note gives the current version and the license facts.

Evidence tags: **[doc]** a docs page at the named tag. **[src]** source code or a repo file at the named tag. **[spike]** a local test in the agent sandbox on 2026-12-14. **[inference]** a conclusion that no source states.

## The six rules of the spec check

1. The plans have each resource address of the spec, and no other managed resource (exact set).
2. Each spec value is in the planned values (subset).
3. A list item matches the item at the same position.
4. A JSON string, for example a bucket policy, compares as data.
5. `lifecycle` (for example `prevent_destroy`) and the `terraform` backend block (for example `use_lockfile`) come from the `.tf` files. No plan shows them.
6. The spec agrees with the provider schema before the code exists.

## Answer

1. **OpenTofu is not a drop-in for this repo today.** `tofu test` crashes on the `account` tests, because the component has an `import` block and the tests use `mock_provider` (opentofu#4776, open). The lock file also gets a new provider address, `registry.opentofu.org/hashicorp/aws`, with other hashes. OpenTofu adds no feature for rules 1 to 6. [spike] [src]
2. **Chainsaw is the best fit for rules 1 to 5.** Its assertion tree is a partial YAML document. A map checks only the keys that it has (rule 2). A list must have the same length, and each item matches the item at the same position (rule 3). A key in parentheses is a JMESPath expression: `(parse_json(policy))` gives rule 4, and `(sort(keys(@)))` gives rule 1. `yq -p hcl` turns a `.tf` file into JSON, so the same kind of tree checks rule 5. Chainsaw runs with `--no-cluster`. [src] [spike]
3. **No tool in this note does rule 6.** `terraform validate` on a stub `.tf` file with the spec values finds a wrong attribute name and a wrong type. But the stub is a second copy of the spec. [spike] [inference]
4. **Kyverno CLI with CEL is the second choice.** It checks any JSON offline, but CEL has no recursion. So each spec value becomes one CEL expression, as with checkov. [spike] [inference]
5. **KICS and tflint use Rego or Go for custom rules, kyverno-json is archived, and terratest is a Go library.** The owner rejected Rego and wants no deep custom code, so these tools are out. [src]

The smallest set has four tools:

- Terraform: the mock tests make the plans.
- jq: one line makes a map of address to planned values.
- Chainsaw: one contract file for each component.
- yq: it reads the `.tf` files.

jq, yq and Terraform are in the sandbox already. Chainsaw is the only new tool. Rule 6 stays open. [inference]

## OpenTofu

| Claim | Source |
|---|---|
| The latest release is v1.13.11, on 2026-11-30. v1.12.13 came out on the same day. The last prerelease is v1.13.0-rc1 (2026-09-17). No v1.14 tag exists. | [src] GitHub releases of `opentofu/opentofu` |
| The license is MPL-2.0. | [src] `LICENSE` at `v1.13.11` |
| OpenTofu is a CNCF sandbox project, accepted on 2025-04-23. | [doc] `cncf/landscape` `landscape.yml`, item OpenTofu |
| OpenTofu v1.12 and later ignore `required_version` in a `.tf` file. Only a `.tofu` file or a `language { compatible_with { opentofu = ... } }` block sets the OpenTofu version. So `required_version = "~> 1.17.0"` in `versions.tf` does not stop `tofu`. | [src] `internal/configs/parser_config.go` L111-118, L343-346. [doc] `language/settings/index.mdx`. [spike] `tofu init` and `tofu validate` passed |
| A `.tofu` file hides the `.tf` file with the same base name. A `.tofutest.hcl` file hides the `.tftest.hcl` file with the same base name. | [doc] `language/files/index.mdx` L20-27, `cli/commands/test/index.mdx` L78-92 |
| `tofu init` writes `provider "registry.opentofu.org/hashicorp/aws"` in `.terraform.lock.hcl`, in place of `registry.terraform.io`. It keeps the version, but not the hashes, because "the OpenTofu project's provider releases are not byte-for-byte identical". | [spike] `tofu init` with a filesystem mirror of the cached `hashicorp/aws` 6.75.0. [doc] `language/files/dependency-lock.mdx` |
| The S3 backend supports `use_lockfile = true` (S3 conditional writes). | [doc] `language/settings/backends/s3.mdx` L10-11, L409 |
| `tofu test` crashes on the `account` component: "Importing is not supported in testing context. providerForTest must not be used to call ImportResourceState". The cause is the `import` block in `main.tf`. Terraform v1.17.3 passes the same tests. | [spike]. [src] `internal/tofu/provider_for_test_framework.go` L166-168. Issue opentofu#4776 (open, labels `accepted`, `core-team`) |
| With the `import` block removed, `tofu test` passed 14 runs. | [spike] |
| Test cleanup does not destroy a `prevent_destroy` resource. It writes `errored_test.tfstate`, but `tofu test` still exits 0. Terraform destroys the resource with no error. | [spike]. Terraform: [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md) |
| `tofu test` has `mock_provider`, `mock_resource`, `mock_data`, `override_resource`, `override_data`, `override_module` and `expect_failures`. Since v1.12, `override_resource` can name one instance of `count` or `for_each`, or all instances with a wildcard. `-json-into=<file>` writes the JSON output to a file. | [doc] `cli/commands/test/index.mdx` L113-115, L169-203, L552-606 |
| An assert "must reference a resource, data source, variable, output or module from the main code". So an assert cannot list all resources of a module (rule 1) or read `lifecycle` (rule 5). | [doc] `cli/commands/test/index.mdx` L205-216. [inference] |
| The configuration in `tofu show -json` has the same resource fields as Terraform: no `lifecycle` key and no backend. | [src] `internal/command/jsonconfig/config.go` L25-26, L79-113 |
| OpenTofu has no policy engine. The RFC for native Rego (opentofu#370) closed as "not planned" on 2024-01-18. The reason: "this should be done as an external provider datasource, or a future provider function". | [src] issue opentofu#370 |
| RFC `20260406-linting.md` adds built-in lint rules that live in the OpenTofu code. Custom lint rules of an organization are "intentionally not included". No other RFC in `rfc/` is about policy, contracts or test asserts. | [src] `rfc/` at `7c24973048c7` |

`tofu test` asserts can express the same rules as `terraform test` asserts. The other research note on `.tftest.hcl` asserts covers that topic.

## Other tools

| Tool | Version, date | License | CNCF | Offline | Input | Contract language | Rules |
|---|---|---|---|---|---|---|---|
| Chainsaw | v0.2.15, 2026-05-06 | Apache-2.0 | a project of the Kyverno org. Kyverno is graduated (2026-03-16) | yes, `--no-cluster` | any JSON or YAML from a `script` step | assertion tree (YAML with JMESPath keys) | 1, 2, 3, 4. 5 with `yq -p hcl` |
| Kyverno CLI, `ValidatingPolicy` with `evaluation.mode: JSON` | v1.20.0, 2026-11-12 | Apache-2.0 | graduated | yes, `kyverno apply --json` | any JSON | CEL, one expression per check | 1, 2, 3, 4, each value by hand. 5 with `yq -p hcl` |
| kyverno-json | v0.0.3, 2024-05-31 | Apache-2.0 | none of its own | yes | any JSON | assertion tree | archived. Out |
| KICS | v2.2.3, 2026-12-04 | Apache-2.0 | on the landscape, not a CNCF project | yes | HCL, plan JSON | Rego | out (Rego) |
| tflint | v0.66.0, 2026-11-08 | MPL-2.0 | no | yes | HCL | Go plugins. Rego through `tflint-ruleset-opa` ("Experimental") | out (Go or Rego) |
| terratest | `modules/core/v2.0.0`, 2026-09-23 | Apache-2.0 | no | the plan needs real provider credentials | plan JSON through Go structs | Go tests | out (custom Go code) |
| yq | v4.54.3 (sandbox), HCL input since v4.50.1 (2025-12-14) | MIT | no | yes | HCL, YAML, JSON | yq expressions | a reader for rule 5, not a checker |
| `terraform validate` | v1.17.3 | BUSL-1.1 (Terraform itself) | no | yes, with the provider in the plugin cache | HCL | the provider schema | 6, on a stub `.tf` file |

### Chainsaw

| Claim | Source |
|---|---|
| "Chainsaw can be run without any connection to a Kubernetes cluster" with `chainsaw test --no-cluster`. Operations that need a cluster then fail. | [doc] `website/docs/configuration/options/no-cluster.md` at `v0.2.15` |
| A `script` operation runs a shell command. Its `check` gets `$stdout` and `$error`. | [doc] `website/docs/operations/script.md`, `general/checks.md` |
| Chainsaw uses kyverno-json assertion trees. It pins `github.com/kyverno/kyverno-json v0.0.4-0.20241008103124-b294ee72a2bf`. | [doc] `quick-start/assertion-trees.md`. [src] `go.mod` at `v0.2.15` |
| A map node checks each key of the tree. A key that is not in the input gives "field not found in the input object". Other keys of the input are not checked. | [src] kyverno-json `pkg/core/assertion/assertion.go` L74-140 at `b294ee72a2bf` |
| A list node "first compares the length", then checks each item against the item at the same index. | [src] same file, L30-56 |
| A key in parentheses is a JMESPath expression. `parse_json(string)` decodes a JSON string. | [doc] `quick-start/assertion-trees.md`, `reference/jp/examples/parse_json.md` |
| `chainsaw assert -f tree.yaml -r file.json` looks up the input as a Kubernetes object. A plan JSON has no `apiVersion` or `kind`, so the assert failed with "invalid type for: <nil>". Use a `script` step. | [src] `pkg/commands/assert/command.go` L94-115. [spike] |
| The tree below passed on the planned values of the `account` tests. It failed on each of these inputs, and gave the path and the expected value. The inputs: an extra resource, a missing resource, `noncurrent_days` 30, policy `Effect` `Allow`, a second item in `rule`, `1` and `"true"` in place of `true`. `chainsaw test` then exits 1. | [spike] |
| A false `prevent_destroy` in `main.tf` failed the `yq` step: "Invalid value: false: Expected value: true". | [spike] |
| A `try` block stops at the first failed operation. So one run shows the first failure only. | [spike] |
| Chainsaw is not in the mise registry under a short name. The aqua backend name is not checked. | [spike] `mise registry` |

The contract for the `account` component. Rules 1 to 4 check the plan. Rule 5 checks the `.tf` files:

```yaml
apiVersion: chainsaw.kyverno.io/v1alpha1
kind: Test
metadata:
  name: account-spec
spec:
  steps:
  - try:
    - script:
        skipLogOutput: true
        content: cat planned.json
        check:
          ($error): null
          (parse_json($stdout)):
            (sort(keys(@))):
            - aws_s3_bucket.state
            - aws_s3_bucket_lifecycle_configuration.state
            - aws_s3_bucket_ownership_controls.state
            - aws_s3_bucket_policy.state
            - aws_s3_bucket_public_access_block.state
            - aws_s3_bucket_server_side_encryption_configuration.state
            - aws_s3_bucket_versioning.state
            aws_s3_bucket_lifecycle_configuration.state:
              rule:
              - status: Enabled
                noncurrent_version_expiration:
                - noncurrent_days: 90
            aws_s3_bucket_policy.state:
              (parse_json(policy)):
                Statement:
                - Sid: DenyWithoutTLS
                  Effect: Deny
                  Principal: "*"
                  Action: "s3:*"
                  Condition:
                    Bool:
                      aws:SecureTransport: "false"
            # The other resources of spec.yaml, as they are.
    - script:
        skipLogOutput: true
        content: yq -p hcl -o json main.tf
        check:
          ($error): null
          (parse_json($stdout)):
            resource:
              aws_s3_bucket:
                state:
                  lifecycle:
                    prevent_destroy: true
    - script:
        skipLogOutput: true
        content: yq -p hcl -o json versions.tf
        check:
          ($error): null
          (parse_json($stdout)):
            terraform:
              backend:
                s3:
                  use_lockfile: true
```

The glue: one `jq` line makes `planned.json` from the mock tests, then `chainsaw test --no-cluster`:

```sh
terraform test -json -verbose \
  | jq -c 'select(.type == "test_plan") | .test_plan.resource_changes | map(select(.mode == "managed") | {key: .address, value: .change.after}) | from_entries'
```

The command writes one line for each `command = plan` run. A shell loop writes each line to `planned.json` and runs Chainsaw. A `terraform show -json` plan in CI has the same `resource_changes`. [spike] [inference]

Differences from `lib/hooks/check-spec/terraform.py`:

- A spec list must have the same length as the planned list. The script accepts a longer planned list. [src] `lib/hooks/check-spec/terraform.py` L91-95. [spike]
- The spec writes `(parse_json(policy))` in place of `policy`, and `(sort(keys(@)))` for the address set. So the spec becomes the Chainsaw test file, not the `spec.yaml` of today. [inference]
- `yq` puts two blocks with the same name (for example two `rule` blocks) into one map with duplicate keys. This is correct for `lifecycle` and `backend`, which occur once. It is not correct for repeated blocks. [spike]
- kyverno-json, the library of the assertion trees, is archived, and its README says "JMESPath based JSON processing is deprecated". Chainsaw pins a 2024 commit of it. Chainsaw can change its tree engine later. [src] [inference]

### Kyverno CLI

| Claim | Source |
|---|---|
| `kyverno apply` has `--json` ("Path to JSON payload files"). A `ValidatingPolicy` with `evaluation.mode: JSON` checks the payload with CEL. The repo tests run such a policy on a Terraform plan (`resource_changes`). | [src] `cmd/cli/kubectl-kyverno/commands/apply/command.go` L224 at `v1.20.0`. `test/cli/test-validating-policy/json-multi-document/` |
| The Kyverno CEL libraries have `json.unmarshal`. | [doc] `docs/user/cel-cost-limits.md` L43. [spike] |
| One policy with three CEL expressions (address set, `noncurrent_days`, policy `Effect`) passed on the planned values and failed on bad input. `kyverno apply` exits 1 on a failure. | [spike] |
| "CEL programs cannot loop forever". So a CEL expression cannot walk a spec of any depth, and each spec value needs its own expression. | [doc] `google/cel-spec` `doc/langdef.md` L13. [inference] |
| kyverno-json is archived. Its last release is v0.0.3 (2024-05-31). Its README says: "Kyverno has transitioned to CEL (Common Expressions Language) and JMESPath based JSON processing is deprecated". | [src] `kyverno/kyverno-json` `README.md` at `5c6a65aaede3`, GitHub repo flag |

### KICS, tflint, terratest

| Claim | Source |
|---|---|
| "The queries are written in Rego". | [src] KICS `docs/creating-queries.md` L3 at `v2.2.3` |
| A tflint plugin is a binary that talks gRPC through `go-plugin`. The template uses the Go `tflint-plugin-sdk`. | [src] tflint `docs/developer-guide/plugins.md` L7-11 at `v0.66.0` |
| `tflint-ruleset-opa` is "Experimental: TFLint ruleset plugin for writing custom rules in Rego". | [src] GitHub repo description of `terraform-linters/tflint-ruleset-opa` |
| terratest has `InitAndPlanAndShowWithStruct` in `modules/terraform/plan.go`. The checks are Go code. | [src] `gruntwork-io/terratest` `main` |

### Rule 6

| Claim | Source |
|---|---|
| `terraform validate` on a stub file with a typo (`noncurrent_dayz`) and a wrong type (`block_public_acls = "yes"`) gave "Unsupported argument", "Incorrect attribute value type" and "Missing required argument". | [spike] |
| None of Chainsaw, Kyverno, KICS, tflint or terratest reads `terraform providers schema -json`. A check of a YAML spec against the provider schema still needs a converter. | [inference] |

## Open questions

- Can one Chainsaw test read many plan files with bindings, in place of a shell loop?
- Does the aqua registry have `kyverno/chainsaw`, so that mise can install it?
- Does the Chainsaw JSON schema (`website/docs/reference/json-schemas.md`) let `check-jsonschema` check the shape of the contract file?

## Blocked hosts

`mise-versions.jdx.dev` did not answer, and `api.github.com` timed out once for mise. The agent got each file from `raw.githubusercontent.com`, `api.github.com` and the GitHub release downloads. It did not try `opentofu.org`, `kyverno.io` or `landscape.cncf.io`.
