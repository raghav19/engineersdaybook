---
status: accepted
---

# Names from the project and the region code

Each AWS resource of the lab needs a name. The names of 2026-12-11 had the region two times, for example `gpu-inference-use1-private-use1-az1`. An agent writes most of the Terraform, so the rule must be easy to apply, and a check must find each wrong name.

## Decision

- **Three patterns.** Each name has the project, then the account or the environment and the region code, then what it is ([ADR 0018](0018-values-in-terraform-roots-and-kustomize-overlays.md)):

  | Scope | Pattern | Example |
  |---|---|---|
  | One account: the `bootstrap` component | `<project>-<account>-<what>` | `gpu-inference-dev-tfstate` |
  | One environment in one region: each other component | `<project>-<env>-<region code>-<what>` | `gpu-inference-dev-use1-weights` |
  | One AZ | `<project>-<env>-<region code>-<what>-az<N>` | `gpu-inference-dev-use1-nat-az1` |

- **The region code** is the start of the AZ IDs of the region: `use1` for `us-east-1`. It is the only short form of the region. The full region (`us-east-1`) is only in the provider.
- **The AZ** is `az<N>`, the end of its AZ ID. The region code is already in the name, so the name never has the full AZ ID.
- **No account ID** in a name.
- **Where the values come from** (ADR 0018):
  - `<project>` is the `Project` tag of the root.
  - `<account>` and `<env>` are literals in the root.
  - The module finds the region code with a data source: the start of the AZ IDs of the region.
  - Each AZ is a literal in the root, such as `az1`. The module makes the AZ ID: `"${local.region_code}-az1"`.
- **Each component builds the prefix once**, in `local.name`. Each resource adds only its `<what>`: `bucket = "${local.name}-weights"`.
- **A check finds each wrong name.** `lib/hooks/terraform-test.sh` runs the mock tests of each module in `modules/` with `terraform test -json -verbose`. `lib/hooks/check-names.py` reads the plan of each `run` and checks the `name`, the `bucket` and the `Name` tag of each resource. The check needs no AWS access. Each module must have a mock test, so the check has a plan to read.
  - The check takes the prefixes from the folders in `accounts/`: `<project>-<account>` and `<project>-<env>` ([#745](https://github.com/raghav19/engineersdaybook/pull/745)). A name must start with one prefix. After the prefix, each part is in the name only once, so `use1-private-use1-az1` fails.
  - One module can make a global name and a regional name, for example `modules/storage/s3/`. So the check accepts each prefix in each module.
- **The check runs by default.** prek runs it after each edit of a `.tf` file in `modules/` (the Claude Code hook `prek-on-edit.sh`), at each commit, and in CI for each PR.

### The names

| Resource | Name |
|---|---|
| State bucket | `gpu-inference-dev-tfstate` |
| Budgets | `gpu-inference-dev-account-monthly`, `gpu-inference-dev-project-monthly` |
| Weights bucket | `gpu-inference-dev-use1-weights` |
| ECR repos | `gpu-inference-dev-use1/vllm`, `gpu-inference-dev-use1/models`, `gpu-inference-dev-use1/coraza-waf` |
| Secret | `gpu-inference-dev-use1/api-keys` |
| VPC and EKS cluster (`cluster_name`) | `gpu-inference-dev-use1` |
| Internet gateway | `gpu-inference-dev-use1-igw` |
| Subnets | `gpu-inference-dev-use1-private-az1`, `gpu-inference-dev-use1-public-az1`, and the same for az4 and az6 |
| Route tables | `gpu-inference-dev-use1-public`, `gpu-inference-dev-use1-private-az1`, and the same for az4 and az6 |
| NAT gateways and their Elastic IPs | `gpu-inference-dev-use1-nat-az1`, and the same for az4 and az6 |
| S3 endpoint | `gpu-inference-dev-use1-s3` |
| Access node, its security group and its IAM role | `gpu-inference-dev-use1-access-node` |

## Considered options

- **The full region (`us-east-1`) in each name.** Easy to read. But an AZ ID still needs `use1`, so the repo has two forms of the region.
- **The AZ letter (`-a`).** AWS maps the letters to other AZs in each account. The capacity facts of the lab are by AZ ID.
- **A names test that the agent writes in each component.** The agent writes the name and the test, so one mistake passes both. `check-names.py` gets the expected values from outside the test.
- **Conftest with Rego.** A policy language that is new to the repo, for one rule.

## Consequences

- A load balancer name has at most 32 characters. `gpu-inference-dev-use1-` uses 23, so `<what>` has 9 or fewer. In `preprod`, `<what>` has 5 or fewer.
- The check reads only the resources that a mock test plans. A resource with `count = 0` in each test is not checked.
- The check does not see the names that a controller makes in the cluster, such as the AWS Load Balancer Controller.
- The check does not know the region code, because no folder of a root has it. So it does not stop a regional name with no region code, for example `gpu-inference-dev-weights`. A name of the `bootstrap` component that has the region code also passes the check.
- `terraform test` runs two times for each module: once for the readable result, once for the plans. Each run of `storage/s3` takes about 1 second.
- A change of the `Project` tag, the account name or the environment name changes each name. Terraform then replaces most resources, and `prevent_destroy` stops the plan of the kept data.
