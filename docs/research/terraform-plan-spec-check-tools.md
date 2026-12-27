# Upstream tools that compare a Terraform plan with a spec

Question: Can an upstream tool replace `lib/hooks/check-spec/terraform.py` (174 lines, Python), or make it smaller? Can a spec that has the same structure as the plan JSON use a generic matcher? The tool must keep the five rules of the script and run offline in prek and in GitHub Actions.

Source: read on 2026-12-14 by three agents in parallel, each with one approach. The Terraform v1.17.x docs in `hashicorp/web-unified-docs` and the source of `hashicorp/terraform` v1.17.3. The docs and source of conftest v0.71.1, OPA v1.23.2, trivy v0.77.0, checkov 3.4.15, terraform-compliance 1.17.2, CUE v0.18.0, check-jsonschema 0.40.0 and the jq 1.8 manual. The mise registry. Local tests with Terraform v1.17.3, jq 1.8.2 and the OPA of trivy 0.77.
Related: [terraform-lifecycle-verification](terraform-lifecycle-verification.md): an override file sets `lifecycle` and the backend with no parse of the `.tf` files.
Related: [terraform-module-minimal-validators](terraform-module-minimal-validators.md): replaces the spec check with plain `terraform test` asserts and the upstream hooks. It accepts the gap on rules 1 and 5.
Related: [terraform-name-check-tools](terraform-name-check-tools.md): checkov YAML policies are also a poor fit for the name rules of ADR 0017. That note answers the open question on checkov only in part.
Related: [agent-harness-controls](agent-harness-controls.md): rank 7 (conftest on the plan) and the conftest basics. This note answers its open item on trivy and Rego.
Related: [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): conftest on `terraform show -json` in the CI plan job.
Related: [terraform-custom-conditions](terraform-custom-conditions.md): a `check` block only warns, so it cannot carry a spec rule.
Related: [terraform-native-policy-tools](terraform-native-policy-tools.md): Terraform policy and Sentinel ship under a HashiCorp EULA. Test asserts give clear errors for rules 1 and 5 and for an undeclared resource. That note also rates the Kyverno CLI, KICS and Steampipe.
Related: [opentofu-and-hcl-contract-tools](opentofu-and-hcl-contract-tools.md): a Chainsaw assertion tree and `yq -p hcl` keep rules 1 to 5 with no Rego. OpenTofu, Kyverno CLI, KICS, tflint and terratest do not do better.

Evidence tags: **[doc]** a docs page. **[src]** source code at the named tag. **[spike]** a local test in the agent sandbox on 2026-12-14. **[inference]** a conclusion that no source states.

## The five rules of the script

1. The plans have each resource address of the spec, and no other managed resource (exact set).
2. Each spec value is in the planned values of its resource. Other keys can have any value (subset).
3. A list item matches the item at the same position.
4. The script parses a JSON string, for example a bucket policy, and compares it as data.
5. `lifecycle` and the `terraform` block come from the `.tf` files.

## Answer

1. **No tool removes all the custom code.** No Terraform output shows `lifecycle` or the backend block. So each approach needs a parse of the `.tf` files for rule 5.
2. **conftest is the only tool that covers the five rules.** One generic Rego file of about 60 lines reads `spec.yaml` as it is, through `--data`. conftest parses the `.tf` files itself. The trade: Rego replaces Python, and `conftest verify` replaces the Python test. A `jq` step must still prepare the plans.
3. **Asserts in a `.tftest.hcl` file cover rules 2, 3 and 4 with no new tool.** Rules 1 and 5 stay as a few lines of shell. The spec then lives in a test file, not in one `spec.yaml`.
4. **CUE is a medium fit, and JSON Schema, `jq contains`, trivy, checkov and terraform-compliance are poor fits.** See the table.
5. **A spec with the structure of the plan does not remove the address step.** The plan lists resources in an array, so each tool still matches by `address`. [inference]

## Facts about the plan JSON

| Claim | Source |
|---|---|
| The resource keys of the `configuration` section are `address`, `mode`, `type`, `name`, `provider_config_key`, `provisioners`, `expressions`, `schema_version`, `count_expression`, `for_each_expression`. No `lifecycle` key and no backend exist. | [doc] `content/terraform/v1.17.x/docs/internals/json-format.mdx`, "Configuration Representation" |
| The `resource` struct has only these fields plus `depends_on`. The `config` struct has only `provider_config` and `root_module`. The provider config has `version_constraint`. | [src] `internal/command/jsonconfig/config.go` L22-25, L35, L72-109 |
| `terraform-config-inspect` has no lifecycle field and no backend field. | [src] `tfconfig/module.go`, master |
| A `test_plan` message of `terraform test -json -verbose` has `resource_changes`, `relevant_attributes`, `provider_schemas` and the format versions. It has no `planned_values` and no `configuration`. So the script reads `resource_changes[].change.after`. | [src] `internal/command/views/test.go` L594-617, `jsonplan/plan.go` L198-233. [spike] |
| A `command = apply` run sends `test_state`, not `test_plan`. | [src] `internal/command/views/test.go` L569 |
| The verbose output of the `account` tests was 242 MB. Almost all of it was `provider_schemas`. The sandbox `/tmp` has 512 MB. | [spike] |
| The test state "starts empty" and is "entirely separate from any existing state". So `terraform test` cannot check the real plan in CI. | [doc] `language/tests/index.mdx`, "State Management" |
| Test cleanup destroys a `prevent_destroy` resource with no error. | [spike] |

## Approaches

| Approach | Spec format | Rules | Custom code left | Version, date | Verdict |
|---|---|---|---|---|---|
| conftest (OPA) | `spec.yaml` as it is, through `-d` | 1-5 | about 60 lines of Rego, and a `jq` step for the JSON lines | conftest v0.71.1, 2026-10-06. OPA v1.23.2, 2026-12-09 | medium |
| Asserts in `spec.tftest.hcl`, mock, `command = plan` | `aws_x.y.attr[0].k == v`, `jsondecode(...)` | 2, 3, 4 | rule 1: about 3 lines of shell over `resource_changes`. Rule 5: a `grep` of `versions.tf` | Terraform v1.17.3 | medium |
| CUE `cue vet` | `.cue`. YAML is "always interpreted as data" | 1-4 | a comprehension that maps the plans to `{address: after}`, and rule 5 | v0.18.0, 2026-11-24 | medium |
| JSON Schema (`check-jsonschema`) | a schema per plan, about 4 times the lines of `spec.yaml` | 1, 2, 3 | rule 4, rule 5, and a step that reads the JSON lines | 0.40.0, 2026-11-28 | poor |
| jq `contains` | none | not correct | all | jq 1.8.2 | poor |
| trivy custom checks | Rego against the trivy `cloud` schema | none, in a generic way | all | v0.77.0, 2026-12-01 | poor |
| checkov YAML policies | one policy for each attribute | 2 only | a generator, rule 1, rule 5 | 3.4.15, 2026-12-13 | poor |
| terraform-compliance | BDD feature files, each resource by hand | 2 only | rules 1 and 5 | 1.17.2, 2026-11-12 | poor |
| `postcondition` in the `.tf` files | conditions in the code | 2, 4 | rules 1 and 5 | Terraform v1.17.3 | poor. The spec moves into the files that the agent edits. [inference] |
| regula, terrascan | none | none | none | archived (2024, 2025) | out |

### conftest

| Claim | Source |
|---|---|
| `--combine` gives all files to the policy as one input. `--data` loads data files. | [src] conftest `docs/options.md` L30, L124 |
| conftest parses a `.tf` file with its hcl2 parser (hcl2json v0.6.7). | [src] conftest `parser/parser.go` L198, `parser/hcl2/hcl2.go` |
| The conftest JSON parser takes one document, not JSON lines. So `jq -n '[inputs \| select(.type=="test_plan").test_plan \| del(.provider_schemas)]'` must prepare the plans. | [spike] |
| `object.subset` recurses into maps only. It compares an array as a run of equal items, so a list of partial maps fails. | [src] OPA `v1/topdown/subset.go` L86-155 |
| Rego does not allow recursion, so the match uses the `walk` built-in. | [src] OPA `v1/ast/compile.go` L1309 |
| mise installs conftest from `aqua:open-policy-agent/conftest`. The upstream pre-commit hook is `language: golang` and builds from source. | [src] mise `registry/conftest.toml`, conftest `.pre-commit-hooks.yaml` |
| The Rego below, run by the OPA of trivy 0.77 on real `account` plans, gave 0 findings on good input. It gave the 6 expected findings on bad input: an extra resource, a wrong `noncurrent_days`, a changed policy value, `true` against `1`, `prevent_destroy` and `use_lockfile`. | [spike] |

Limits of the Rego, compared with the script:

- It parses a JSON string only when the string is a top-level attribute, for example `policy`. [inference]
- It does not check an empty `{}` or `[]` in the spec, or unknown top-level keys of the spec.
- It splits an address at `.` and `[`, so it does not support module addresses. The script has the same limit.
- The spike did not run conftest itself, and did not test the rules "in no plan" and "planned removal".

```rego
package main

planned contains [c.address, c.change.after] if {
	some f in input; some plan in plans(f.contents)
	some c in plan.resource_changes; c.mode == "managed" }
plans(x) := [x] if is_object(x)
plans(x) := x if is_array(x)
addresses := {a | some [a, _] in planned}
deny contains sprintf("%s: not in the spec", [a]) if { some a in addresses; not data.resources[a] }
deny contains sprintf("%s: in no plan", [a]) if { some a, _ in data.resources; not a in addresses }
deny contains sprintf("%s: planned removal", [a]) if some [a, null] in planned
deny contains sprintf("%s %v: want %v, got %v", [a, path, want, got]) if {
	some [a, after] in planned; after != null
	walk(data.resources[a], [path, want]); not is_object(want); not is_array(want)
	path[0] != "lifecycle"; got := value(after, path); want != got }
value(after, path) := object.get(json.unmarshal(after[path[0]]), array.slice(path, 1, count(path)), null) if {
	count(path) > 1; is_string(after[path[0]]) } else := object.get(after, path, null)
deny contains sprintf("%s: lifecycle %s is not %v", [a, k, want]) if {
	some a, r in data.resources; some k, want in r.lifecycle
	[t, n] := split(split(a, "[")[0], ".")
	not lifecycle_has(t, n, k, want) }
lifecycle_has(t, n, k, want) if { some f in input; f.contents.resource[t][n][_].lifecycle[_][k] == want }
deny contains sprintf("terraform.backend.%s.%s is not %v", [b, k, want]) if {
	some b, cfg in data.terraform.backend; some k, want in cfg; not backend_has(b, k, want) }
backend_has(b, k, want) if { some f in input; f.contents.terraform[_].backend[b][_][k] == want }
```

Run: `conftest test --combine -d spec.yaml -p policy main.tf versions.tf plans.json`.

### trivy

| Claim | Source |
|---|---|
| The plan scanner converts the plan back to HCL and sets `WithScanRawConfig(false)`. So a custom check on a plan sees only the `input.aws.*` schema. | [src] trivy `pkg/iac/scanners/terraformplan/tfjson/scanner.go` L59 |
| With `--raw-config-scanners=terraform`, the `terraform-raw` input lists top-level attributes only. The nested `lifecycle` and `backend` blocks are not there. | [src] `pkg/iac/rego/schemas/terraform-raw.json`. [spike] |

### CUE

| Claim | Source |
|---|---|
| A closed struct (`close()`) refuses a key that the spec does not have. A list matches by position, and its length must be the same, unless the list ends with `...`. | [src] cue `doc/ref/spec.md` L1375-1410, L1888-1897 |
| Unification adds a spec key that the plan does not have, with no error. Only a required field (`x!`) fails. So each spec key needs `!`, or a typo passes. | [src] `cmd/cue/cmd/testdata/script/vet_req.txtar`. [inference] |
| `json.Validate` checks a JSON string against a CUE value. | [src] cue `pkg/encoding/json/manual.go` L133 |
| The errors give the path, then `conflicting values X and Y`, `field not allowed` or `field is required but not present`. | [src] cue `internal/core/adt/errors.go` L237, L575 |
| When two test runs plan different values for one address, unification gives a false conflict. The script checks each plan apart. | [inference] |
| mise installs CUE from `aqua:cue-lang/cue`. | [src] mise `registry/cue.toml` |

### JSON Schema and jq

| Claim | Source |
|---|---|
| A JSON Schema implementation "MUST NOT automatically decode" the string of `contentSchema`. So a schema cannot check a policy string. | [doc] json-schema-spec `specs/jsonschema-validation.md` L527-545 |
| check-jsonschema reads JSON, YAML, JSON5 and TOML. It does not read JSON lines. Its error gives the expected value but not the actual value. | [src] check-jsonschema 0.40.0 `docs/usage.rst`, `src/check_jsonschema/reporter.py` L72 |
| jq `contains`: "A string B is contained in a string A if B is a substring of A. An array B is contained in an array A if all elements in B are contained in any element in A." | [doc] jq `docs/content/manual/v1.8/manual.yml` L1646 |
| `["a","b"]\|contains(["b","a"])` gives `true`. So `contains` does not check list order. | [spike] |

## Open questions

- Does `-d spec.yaml` put `resources` at the root of `data`? A real conftest run must prove it.
- Does checkov make network calls with no API key?
- The comment on `run "policy_denies_requests_without_tls"` in `components/account/tests/` says the policy is "known only after apply". In the spike, the policy showed in `test_plan` in 4 runs. The comment can be out of date.

## Blocked hosts

The proxy refused `jqlang.org`, `pkg.go.dev` and `check-jsonschema.readthedocs.io`. The agents read the same docs from `raw.githubusercontent.com` and `github.com`. A PreToolUse hook of the repo blocked `terraform show -json`, so no spike read a saved plan.
