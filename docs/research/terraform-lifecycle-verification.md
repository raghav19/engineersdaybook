# Lock lifecycle and the backend with Terraform override files

Question: How can the contract of a Terraform module hold `lifecycle` (`prevent_destroy`), `depends_on` and the backend (`use_lockfile`)? Can a Terraform builtin do it with no compare script?

Source: read on 2026-12-27: https://developer.hashicorp.com/terraform/language/files/override. Spikes in the agent sandbox on 2026-12-27 with Terraform v1.17.3, trivy v0.77.0 and `yq`, on scratch copies of `code/gpu-inference/modules/storage/s3/`, with no AWS calls. The earlier options are in a comment on #708: https://github.com/raghav19/engineersdaybook/issues/708#issuecomment-7786329877

Evidence tags: **[doc]** the page above. **[spike]** a local test. **[repo]** a file in this repo on 2026-12-27. **[inference]** a conclusion that no source states.

## Answer

1. **`terraform validate` checks only the spec.** It finds a wrong key in the `lifecycle` block of `spec.yaml`. It does not compare the code with the spec. `code-validate` also passes when the spec says `prevent_destroy: true` and the code says `false`. [spike]
2. **An override file sets the value with no script.** Terraform merges `lifecycle_override.tf` over `main.tf`. The value of the override wins. When the owner approves each override file, a code pull request cannot make the value weaker. [doc] [spike] [inference]
3. **It works for `lifecycle` and the backend, not for `depends_on`.** [doc] [spike]
4. **It has costs.** Trivy does not merge override files. A new module cannot have the override before its code. The docs say to use override files only in special circumstances. [doc] [spike]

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

## Other options

| Option | Result |
|---|---|
| Compare the `lifecycle` blocks of `spec.yaml` and the `.tf` files with `yq -p hcl` and `diff` | It finds `false` against `true`. It needs some lines in `code-validate.sh`. `yq` writes the expression of a `precondition` with no `${...}`, so that block needs one more rule. [spike] |
| `terraform test` with `plan_options { replace = [...] }` | It proves `prevent_destroy` only. The run must fail to pass the check, so a script must read the error. [spike] |
| A backend in its own `backend.tf`, on the check list | It needs no override, because a backend is a top-level block. [inference] |

## Not checked

- The `s3` backend in an override file. The spike used the `local` backend.
- `precondition` and `postcondition` in an override file.
- The trivy argument through the prek hook `terraform_trivy`. The spike ran `trivy config` directly.

## What no option covers

`prevent_destroy` does not stop a destroy when a root removes the full module call. A check of the CI plan for deletes can find that. [inference]
