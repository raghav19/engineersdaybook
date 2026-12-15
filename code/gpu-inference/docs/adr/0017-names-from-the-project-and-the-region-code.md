---
status: accepted
---

# Names from the project and the region code

Each AWS resource of the lab needs a name. The names of 2026-12-11 had the region two times, for example `gpu-inference-use1-private-use1-az1`. An agent writes most of the Terraform, so the rule must be easy to apply, and a check must find each wrong name.

## Decision

- **Three patterns.** Each name has the project, then the region code if the resource is regional, then what it is:

  | Scope | Pattern | Example |
  |---|---|---|
  | Global: the `account` component | `<project>-<what>` | `gpu-inference-tfstate` |
  | Regional: each other component | `<project>-<region code>-<what>` | `gpu-inference-use1-weights` |
  | One AZ | `<project>-<region code>-<what>-az<N>` | `gpu-inference-use1-nat-az1` |

- **The region code** is the start of the AZ IDs of the region: `use1` for `us-east-1`. It is the only short form of the region. The full region (`us-east-1`) is only in the provider.
- **The AZ** is `az<N>`, the end of its AZ ID. The region code is already in the name, so the name never has the full AZ ID.
- **No account ID** in a name.
- **The values come from `config/`** (ADR 0015):
  - `<project>` is the `Project` tag of `config/tags.yaml`.
  - `region_code` is in `config/regions/<region>/region.yaml`. The first regional component (`storage`) adds the file and lists the name in its `setters.yaml`.
  - Each AZ is a value such as `az_1: az1`. Terraform makes the AZ ID: `"${var.region_code}-${var.az_1}"`.
- **Each component builds the prefix once**, in `local.name`. Each resource adds only its `<what>`: `bucket = "${local.name}-weights"`.
- **A variable with a name or a part of a name has `validation` blocks**: the AWS rule of the name, and the pattern above. Example: `state_bucket` in `components/account/variables.tf`. The spec of the component holds each variable with its `type` and the same `validation` blocks. The owner reviews them in the spec, and the code copies them.
- **A check finds each wrong name.** `lib/hooks/terraform-test.sh` runs the mock tests of each component with `terraform test -json -verbose`. `lib/hooks/check-names.py` reads the plan of each `run` and checks the `name`, the `bucket` and the `Name` tag of each resource. The check needs no AWS access. Each component must have a mock test, so the check has a plan to read.
- **The check runs by default.** prek runs it after each edit of a `.tf` file (the Claude Code hook `prek-on-edit.sh`), at each commit, and in CI for each PR.

### The names

| Resource | Name |
|---|---|
| State bucket | `gpu-inference-tfstate` |
| Budgets | `gpu-inference-account-monthly`, `gpu-inference-project-monthly` |
| Weights bucket | `gpu-inference-use1-weights` |
| ECR repos | `gpu-inference-use1/vllm`, `gpu-inference-use1/models`, `gpu-inference-use1/coraza-waf` |
| Secret | `gpu-inference-use1/api-keys` |
| VPC and EKS cluster (`cluster_name`) | `gpu-inference-use1` |
| Internet gateway | `gpu-inference-use1-igw` |
| Subnets | `gpu-inference-use1-private-az1`, `gpu-inference-use1-public-az1`, and the same for az4 and az6 |
| Route tables | `gpu-inference-use1-public`, `gpu-inference-use1-private-az1`, and the same for az4 and az6 |
| NAT gateways and their Elastic IPs | `gpu-inference-use1-nat-az1`, and the same for az4 and az6 |
| S3 endpoint | `gpu-inference-use1-s3` |
| Access node, its security group and its IAM role | `gpu-inference-use1-access-node` |

## Considered options

- **The full region (`us-east-1`) in each name.** Easy to read. But an AZ ID still needs `use1`, so the repo has two forms of the region.
- **The AZ letter (`-a`).** AWS maps the letters to other AZs in each account. The capacity facts of the lab are by AZ ID.
- **A names test that the agent writes in each component.** The agent writes the name and the test, so one mistake passes both. `check-names.py` reads the values from `config/`.
- **Conftest with Rego.** A policy language that is new to the repo, for one rule.

## Consequences

- A load balancer name has at most 32 characters. `gpu-inference-use1-` uses 19, so `<what>` has 13 or fewer.
- The check reads only the resources that a mock test plans. A resource with `count = 0` in each test is not checked.
- The check does not see the names that a controller makes in the cluster, such as the AWS Load Balancer Controller.
- A global name that has the region code passes the check.
- `terraform test` runs two times for each component: once for the readable result, once for the plans. Each run of `account` takes about 1 second.
- A change of the `Project` tag changes each name. Terraform then replaces most resources, and `prevent_destroy` stops the plan of the kept data.
