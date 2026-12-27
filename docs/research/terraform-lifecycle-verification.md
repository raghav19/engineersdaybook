# Check lifecycle, conditions and the backend against the contract

Question: How can the contract of a Terraform module hold `lifecycle` (`prevent_destroy`), the conditions, `depends_on` and the backend (`use_lockfile`)? Can a Terraform builtin do it with no compare script?

Source: read on 2026-12-27: https://developer.hashicorp.com/terraform/language/files/override. Spikes in the agent sandbox on 2026-12-27 with Terraform v1.17.3, trivy v0.77.0 and `yq`, on scratch copies of `code/gpu-inference/modules/storage/s3/`, with no AWS calls. The earlier options are in a comment on #708: https://github.com/raghav19/engineersdaybook/issues/708#issuecomment-7786329877

Evidence tags: **[doc]** the page above. **[spike]** a local test. **[repo]** a file in this repo on 2026-12-27. **[inference]** a conclusion that no source states.

## Answer

1. **`terraform validate` checks only the spec.** It finds a wrong key in the `lifecycle` block of `spec.yaml`. It does not compare the code with the spec. Before #842, `code-validate` also passed when the spec said `prevent_destroy: true` and the code said `false`. [spike]
2. **An override file sets the value with no script.** Terraform merges `lifecycle_override.tf` over `main.tf`. The value of the override wins. When the owner approves each override file, a code pull request cannot make the value weaker. [doc] [spike] [inference]
3. **An override file does not work for all blocks.** Terraform refuses `precondition`, `postcondition`, `validation`, `check` and `depends_on` in it. It ignores `replace_triggered_by` with no error. [doc] [spike]
4. **A `diff` of the settings covers `lifecycle`.** `spec.yaml` holds the block, and `yq` prints one line for each value of the spec and of the code. This repo uses it (#842). [spike] [repo]
5. **A `diff` does not prove a condition.** A `terraform test` run with a bad value and `expect_failures` does. [spike]
6. **An override file has costs.** Trivy does not merge override files. A new module cannot have the override before its code. The docs say to use override files only in special circumstances. [doc] [spike]

## The override file

```hcl
resource "aws_s3_bucket" "bucket" {
  lifecycle {
    prevent_destroy = true
  }
}
```

| Fact | Evidence |
|---|---|
| Terraform treats `override.tf`, `override.tf.json` and each name that ends in `_override.tf` or `_override.tf.json` as an override file. | [doc] |
| Terraform merges a `lifecycle` block argument by argument. | [doc] |
| A backend in an override file takes precedence over the backend of the original configuration. It also applies when the original has no backend. | [doc] [spike], with the `local` backend |
| `depends_on` in an override gives the error "The depends_on argument may not be overridden." | [doc] [spike] |
| The code says `prevent_destroy = false` and the override says `true`: a forced replacement fails with "Instance cannot be destroyed". | [spike] |
| The code has no `lifecycle` block: `code-validate` passes with the override. | [spike] |
| The code does not have the resource: `terraform init` fails with "Missing resource to override". | [spike] |
| Terraform reads override files in the order of their names, and the last one wins. So `z_override.tf` can undo `lifecycle_override.tf`. The check list of `checks.yaml` must match every override file. | [doc] [spike] |

## The costs

| Cost | Evidence |
|---|---|
| Trivy reads the override as a second bucket and gives 6 false findings. With `--skip-files=**/*_override.tf` it gives none, and it still finds a real gap in `main.tf`. | [spike] |
| `spec-validate` fails on a new module that has the override but no `main.tf`: "Missing resource to override". The override must come in a pull request after the code. | [spike] |
| "Over-use of override files hurts readability." The docs recommend a comment in the original file that names the override file. | [doc] |

tflint and `terraform fmt` pass with the override. [spike]

## Each block in an override file

| Block | Result |
|---|---|
| `prevent_destroy`, `ignore_changes`, `create_before_destroy` | Terraform merges it. [spike] |
| `precondition`, `postcondition` | "Can't override precondition blocks", also when the original has none. [spike] |
| `validation` of a variable, `precondition` of an output, `check` | Error. A `check` block can be in its own file with a normal name. [spike] |
| `moved`, `import` | Error. [spike] |
| `replace_triggered_by` | No error and no effect: the plan passes with a reference to a resource that does not exist. The same line in `main.tf` fails. [spike] |

## The compare

```sh
yq -o props '.resource' spec.yaml | { grep -F '.lifecycle.' || true; } | sort
cat ./*.tf | yq -p hcl -o props '.resource' | { grep -F '.lifecycle.' || true; } | sort
```

One line of the output: `aws_s3_bucket.bucket.lifecycle.prevent_destroy = true`.

- It finds a wrong value, an absent block, an extra block, an extra setting, an extra list item and a setting on the wrong resource. The order of the files and the resources makes no difference. [spike]
- The order of a list counts: `[tags, bucket]` and `[bucket, tags]` are different. A `sort` of the lists in `yq` did not work on the HCL input. [spike]
- **Trap:** for two blocks with the same name, `yq -p hcl` keeps only the last one. So an override file that `cat` reads before `main.tf` passes with `prevent_destroy = false`. The hook `tf-module-no-override` stops these files. [spike] [repo]
- The same trap drops the first of two `precondition` blocks. Also, `yq` prints a condition of the spec with `${...}`, and of the code without it. So this compare does not fit conditions. [spike]
- `terraform validate` accepts `lifecycle`, two `precondition` blocks, `depends_on` and `check` in the shape of `spec.yaml`. [spike]

## The proof of a condition

The spike changed `local.max` from 10 to 1000. The condition `length(var.name) < local.max` kept its text, so a `diff` passed. The run with a long name and `expect_failures` failed with "Missing expected failure". [spike]

| Block | Bad value | The run fails for |
|---|---|---|
| `precondition` on a resource | an input variable, or `override_data` for its data source | a weaker or absent block [spike] |
| `postcondition` on a data source | `override_data` | a weaker block [spike] |
| `check` | an input variable | a weaker or absent block [spike] |
| `validation` | an input variable | a weaker block [spike] |

The same test file passes on the spec with no code, because the spec is a Terraform module. [spike]

## The backend

- `terraform validate` accepts `use_lockfilee = true` in an `s3` backend. [spike]
- `terraform init` accepts a root with no backend, and Terraform then uses the local disk. [spike]
- The prek hook `require-pattern` finds both. With two patterns in one hook, one match is enough, so each rule needs its own hook. [spike]

## Other options

| Option | Result |
|---|---|
| `terraform test` with `plan_options { replace = [...] }` | It proves `prevent_destroy` only. The run must fail to pass the check, so a script must read the error. [spike] |
| A backend in its own `backend.tf`, on the check list | It needs no override, because a backend is a top-level block. [inference] |

## Not checked

- The `s3` backend in an override file. The spike used the `local` backend.
- The trivy argument through the prek hook `terraform_trivy`. The spike ran `trivy config` directly.

## What no option covers

`prevent_destroy` does not stop a destroy when a root removes the full module call. A check of the CI plan for deletes can find that. [inference]
