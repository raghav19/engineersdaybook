# Guards in the Terraform

A guard stops a bad value early, with a clear error. Use the first row that fits the value. Add a guard only where nothing else stops a mistake early.

| The value | The guard |
|---|---|
| comes from the host (`TF_VAR_*`), or becomes part of an AWS name | `validation` in `variables.tf`: the naming convention (ADR 0017), the AWS limits (length, characters), and each expected key of a map or list |
| is a literal in a `.tf` file, or a `default` | its entry in `spec.yaml`. `code-validate` stops a code value that is different. |
| is the result of a list data source, for example `aws_subnets` | `postcondition` on the data source: the count or the content. An empty list is not an error. |
| must match the resource that uses it: the AMI architecture and the instance type, an AZ and the instance types that it offers | `precondition` on that resource |
| is outside Terraform and changes by itself, for example a quota | `check` block. It only warns. |
| already stops the plan with a clear error: a single-object data source with no match, a bad CIDR in `cidrsubnet()` | nothing |

Example of a `validation`: `modules/storage/s3/variables.tf`.

## Prove a condition with a bad value

Each `precondition`, `postcondition` and `check` gets one run with a bad value in `tests/guards.tftest.hcl` of its module.

```hcl
run "good_values_pass" {
  command = plan
}

run "two_subnets_are_refused" {
  command = plan
  override_data {
    target = data.aws_subnets.private
    values = { ids = ["subnet-a", "subnet-b"] } # the condition needs 3
  }
  expect_failures = [data.aws_subnets.private]
}
```

- Use the first value past the limit. For a limit of 63 characters, use 64.
- Break one condition in each run. `expect_failures` names the resource, not the condition.
- Keep the run `good_values_pass`. Without it, a condition that refuses each value also passes.
- A `validation` needs no run.

Only `code-validate` runs this file, so an error in it shows in the code PR. A weak or absent condition fails with `Missing expected failure`.

A mock gives a data source an empty list or a random value, and its condition then fails in each test. Put one good value for the data source at the end of each `.tftest.hcl` file of the module, outside the runs:

```hcl
override_data {
  target = data.aws_subnets.private
  values = { ids = ["subnet-a", "subnet-b", "subnet-c"] }
}
```
