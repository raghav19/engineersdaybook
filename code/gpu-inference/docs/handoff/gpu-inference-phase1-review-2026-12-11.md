# Handoff: GPU inference lab, Phase 1 reviewed against the AWS account, split into small PRs

Written on 2026-12-11. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branch, the PRs and the AWS account.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, then the project [`README.md`](../../README.md), [`CONTEXT.md`](../../CONTEXT.md), [the design](../design.md), [the network doc](../network.md), [the capacity model](../capacity-model.md) and Day 0 and Day 1 of [the plan](../plan.md).
Earlier handoff: [`gpu-inference-final-design-2026-12-10.md`](gpu-inference-final-design-2026-12-10.md). The owner merged PR #616 and PR #619, so its next steps 1 and 2 are complete.

## Goal

The owner learns GPU orchestration and inference optimization by building. Phase 1 builds the VPC in code, with the kept parts that it needs: the state bucket, the budgets, the weights bucket and ECR. Phase 2 is EKS and the add-ons. On 2026-12-11 the session reviewed the Phase 1 plan with the AWS skills and with read-only calls to the AWS account. The owner made the decisions below. Nothing is built. The AWS cost is $0.

## State of the work

- This PR holds this handoff and three research notes. No code.
- The sandbox has AWS access: the role `admin` through iron-proxy `aws_auth` (PR #620), 12-hour credentials from the login on the host. Research: [`iron-proxy-aws-auth.md`](../../../../docs/research/iron-proxy-aws-auth.md).
- Research notes of this session (in `docs/research/`):
  - [`github-oidc-aws-trust-claims.md`](../../../../docs/research/github-oidc-aws-trust-claims.md)
  - [`s3-model-loading-runai-vs-mountpoint.md`](../../../../docs/research/s3-model-loading-runai-vs-mountpoint.md)
  - [`aws-lab-cost-and-ecr-facts.md`](../../../../docs/research/aws-lab-cost-and-ecr-facts.md)
- The project docs (`README.md`, `plan.md`, `network.md`, `capacity-model.md`, ADR 0015) do not show these decisions yet. PR 1 changes them.

## The PR split

| Order | PR | Content | AWS cost |
|---|---|---|---|
| 0 | Handoff (this PR) | This document and the research notes | $0 |
| 1 | Pre-reqs | All work that creates no AWS resource: the GPU quota request, the proxy hosts, `config-builder` and `just config`, the checks, the doc updates | $0 |
| 2 | Kept parts | `lib/workflow/terraform.just`, `components/account`, `components/storage`, their config values and `setters.yaml` | Some cents a month |
| 3 | VPC | `components/network`, the proof, the destroy | About $0.16 an hour while it is up |

Each PR is one branch from `main`. Each PR gets its own plan, from this document.

## Decisions of the owner

| Topic | Choice |
|---|---|
| Phase numbers | 0 research and docs (done), 1 the VPC with the kept parts, 2 EKS and the add-ons. The later phases move down by one |
| Region | us-east-1 only. No other region, also not for the spot scores |
| AZs | AZ IDs `use1-az1`, `use1-az4`, `use1-az6` |
| Names | Global: `gpu-inference-<what>`. Regional: `gpu-inference-use1-<what>[-<az id>]`. No account ID. The table is below |
| Subnets | Private `/19`: `10.0.0.0/19`, `10.0.32.0/19`, `10.0.64.0/19`. Public `/26`: `10.0.96.0/26`, `10.0.96.64/26`, `10.0.96.128/26` |
| Routes | 1 public route table for the 3 public subnets: `0.0.0.0/0` → the internet gateway. 3 private route tables, 1 for each private subnet. Each one sends `0.0.0.0/0` to the NAT gateway in the public subnet of the same AZ. It sends the S3 prefix list to the S3 gateway endpoint |
| Access control | A security group on each resource. The default NACL. The default SG with no rules. No public IP for a new instance |
| Tags | `default_tags` on every resource: `Project=gpu-inference`, `Component=<account, storage or network>`, `ManagedBy=terraform`, `Repo=raghav19/engineersdaybook`, plus `Name`. Explicit tags on the root disk of the access node. From Phase 2, the EC2NodeClass and the Load Balancer Controller annotations set the tags |
| S3 | Block Public Access at the account level and on each bucket. "Bucket owner enforced". SSE-S3. Deny when `aws:SecureTransport=false`. State bucket: versioning, noncurrent versions expire after 90 days. Weights bucket: no versioning, incomplete multipart uploads abort after 1 day, `test/` expires after 1 day |
| EBS | Encryption at rest by default (`aws_ebs_encryption_by_default`) |
| ECR | Private repos, no interface endpoints. Basic scan on push. Immutable tags. Lifecycle: untagged images expire 1 day after the push. Keep the newest 2 images in `vllm` and `coraza-waf`, and the newest 1 in `models` |
| Weights | Prefilled from the host: download from Hugging Face, then `aws s3 sync` to the weights bucket. No NAT cost and no copy Job (plan, open question 5 is closed) |
| Weight loading | The Run:ai streamer stays weight path A. The Mountpoint for S3 CSI driver is not used |
| Access node | t4g.nano, AL2023 arm64 (no GPU), `standard` CPU credits, IMDSv2, an encrypted disk, no key pair, no inbound rule, outbound 443 only. Role: `AmazonSSMManagedInstanceCore` plus `test/*` of the weights bucket. It is in `components/network` and it stays for Phase 2. This closes open question 5 of the handoff of 2026-12-10 |
| Flow logs | None (plan, open question 6 is closed) |
| Budgets | 2 budgets with the tags: $100 for the account, and $100 for `Project=gpu-inference`. Email alerts at $50 and $80. The email is only in `TF_VAR_budget_email` on the host |
| Cost view | The owner activates `Project` and `Component` as cost allocation tags in the console, not in Terraform. Cost Explorer: Daily, filter `Project = gpu-inference`, group by `Component`, then by service |
| Checks | prek on each commit, and the same prek in CI (`.github/workflows/checks.yaml`) for each PR. Upstream `antonbabenko/pre-commit-terraform` hooks: `terraform_fmt` (it fixes the files), `terraform_validate`, `terraform_tflint`. tflint runs only in prek and CI. Each component `plan` and `apply` recipe runs `terraform validate` first |
| Capacity | `capacity-model.md` gets a section on the platform capacity: the IPs of each subnet, the vCPU quotas, the Elastic IP quota |
| CI on AWS | Not in Phase 1. See the next section |

### The names

| Resource | Name |
|---|---|
| State bucket (global, in us-east-1) | `gpu-inference-tfstate` |
| Budgets | `gpu-inference-account-monthly`, `gpu-inference-project-monthly` |
| Weights bucket | `gpu-inference-use1-weights` |
| ECR repos | `gpu-inference-use1/vllm`, `gpu-inference-use1/models`, `gpu-inference-use1/coraza-waf` |
| Secret | `gpu-inference-use1/api-keys` |
| VPC, internet gateway | `gpu-inference-use1`, `gpu-inference-use1-igw` |
| Subnets | `gpu-inference-use1-private-use1-az1`, `gpu-inference-use1-public-use1-az1`, and the same for az4 and az6 |
| Route tables | `gpu-inference-use1-public`, `gpu-inference-use1-private-use1-az1` (and az4, az6) |
| NAT gateways, Elastic IPs | `gpu-inference-use1-nat-use1-az1` (and az4, az6) |
| S3 endpoint | `gpu-inference-use1-s3` |
| Access node, its SG, its IAM role | `gpu-inference-use1-access-node` |

`cluster_name` is `gpu-inference-use1`. Both bucket names were free on 2026-12-11 (`head-bucket` returned 404).

## Moved out of Phase 1: CI on AWS

The owner wants to understand the OIDC trust before CI gets an AWS role. So Phase 1 has no GitHub OIDC provider, no CI role, no AMI bot role, no `lab-up` and `lab-down` environments, and no `up` and `down` workflows. ADR 0015 still describes them. The owner applies `account` from the host. The agent applies `storage` and `network` from the sandbox after the owner says "go" on each `terraform plan`.

The choices to explain to the owner are in [`github-oidc-aws-trust-claims.md`](../../../../docs/research/github-oidc-aws-trust-claims.md):

- `sub` with the environment
- the IAM keys `ref`, `repository`, `environment` and `workflow`
- a custom audience such as `gpu-inference-ci`

The owner also wants to scope the CI role down after its first runs.

## AWS facts of 2026-12-11

From read-only calls. The prices are in [`aws-lab-cost-and-ecr-facts.md`](../../../../docs/research/aws-lab-cost-and-ecr-facts.md).

- The G and VT vCPU quotas are **0** (on-demand `L-DB2E81BA`) and **0** (spot `L-3819A6DF`). No request is open. This blocks the GPU nodes, not Phase 1.
- AZ IDs with g6e.xlarge and g6e.12xlarge: use1-az1, az2, az4, az6. g6.xlarge also has az5. t4g.nano is in every AZ except az3.
- Spot placement score for 2 × g6e.xlarge in one AZ: use1-az4 = 9, the other AZs = 1. A quota of 0 can lower the scores (not checked). Run the score again after the quota increase.
- Elastic IP quota: 5, none in use. The only VPC is the default VPC `172.31.0.0/16`. No OIDC provider, budget, NAT gateway, ECR repo, secret or instance exists. One bucket of another project exists, with no bucket policy.
- EBS encryption by default: off. Account-level S3 Block Public Access: not set. Account IMDS defaults: not set. No CloudTrail trail.
- The account is the management account of its organization, so it can activate cost allocation tags.
- The proxy refuses `freetier.us-east-1.api.aws` and `bcm-dashboards.us-east-1.api.aws`. PR 1 adds both hosts to `.devcontainer/policy/agent.yaml`, in the allow rules and in the `aws_auth` rules.
- The sandbox has no `session-manager-plugin`. The proof of PR 3 uses `aws ssm send-command`.

## The quota increase (PR 1)

| Item | Value |
|---|---|
| Region | us-east-1. A quota applies to one region |
| Quotas | `L-DB2E81BA` "Running On-Demand G and VT instances" and `L-3819A6DF` "All G and VT Spot Instance Requests", in vCPU. Karpenter tries spot first, so the lab needs both |
| Value | 52 for each: g6e.12xlarge (48) and one g6e.xlarge (4). g6.xlarge (4) is in the same family |
| Permissions | `servicequotas:RequestServiceQuotaIncrease` and `support:CreateCase`. The role `admin` has both |
| Account | A verified payment method, and the account in good standing. An account with little spend can get a support case with questions, or a part of the value |
| Use case text | "Learning lab: LLM inference with vLLM on EKS in us-east-1. g6e.xlarge, g6e.12xlarge and g6.xlarge nodes from Karpenter, max 52 vCPU, sessions of about 6 hours, all nodes deleted each night. Budget alerts at $50 and $80." |
| Wait | Minutes to a few days |
| Fallback | 8 or 16 vCPU are enough for the request path and rungs 1 to 7 on g6e.xlarge. Only the 1M-context session needs 48 |

```sh
aws service-quotas request-service-quota-increase --region us-east-1 \
  --service-code ec2 --quota-code L-DB2E81BA --desired-value 52
aws service-quotas request-service-quota-increase --region us-east-1 \
  --service-code ec2 --quota-code L-3819A6DF --desired-value 52
aws service-quotas list-requested-service-quota-change-history --region us-east-1 \
  --service-code ec2 --query 'RequestedQuotas[].[QuotaCode,DesiredValue,Status]' --output table
```

The request API has no field for a reason. If AWS opens a support case, reply with the use case text. PR 1 documents the commands in the README.

## Next steps

1. **PR 1, pre-reqs.** Branch `gpu-inference/phase1-prereqs` from `main`.
   - The quota requests, after the owner says "go". → check: both requests are `PENDING` or `CASE_OPENED`.
   - The proxy hosts. The owner runs `just proxy-reload`. → check: `aws freetier get-account-plan-state` answers.
   - `tools/config-builder/` (a copy of part 3, no code change), `clusters/us-east-1/cluster.yaml`, the `justfile` recipe `config`, `.gitignore`. → check: `just config us-east-1` writes an empty `build/us-east-1/config.json`. `config-builder` rejects a name that no `setters.yaml` lists, so the values come with their components.
   - The checks: `prek.toml`, `.tflint.hcl`, `checks.yaml`, `tflint` in `mise.toml` and `.devcontainer/agent/tools/infra.toml`. → check: `prek run --all-files` passes, and `checks.yaml` is green on the PR.
   - The docs: the README (phases, status, "Before Phase 1" with the quota commands, a link to the capacity model), `plan.md`, `network.md`, `capacity-model.md`, ADR 0015. → check: `/asd-ste100` is done, and the links resolve.
2. **PR 2, kept parts.**
   - `terraform.just`. Its `plan` and `apply` run `terraform validate` first.
   - The owner applies `account` from the host with `TF_VAR_budget_email`, then runs `terraform init -migrate-state`.
   - The agent applies `storage` after the owner says "go" on the plan.
   - → check: Block Public Access shows 4 × `true` on the account and on each bucket. Both budgets have the tags. EBS encryption is on. Each ECR repo has its lifecycle policy.
3. **PR 3, VPC.**
   - The agent applies `network` after the owner says "go" on the plan.
   - The proof with `aws ssm send-command`: `curl` to huggingface.co. `checkip` returns the Elastic IP of the NAT gateway in use1-az1. A 500 MB S3 round trip does not show in the NAT metric `BytesInFromDestination`. The instance has no public IP.
   - Then destroy `network`. → check: no NAT gateway and no Elastic IP remain.
4. **The next day after the first tagged resource:** when `Project` and `Component` show in `aws ce list-cost-allocation-tags`, the owner activates them in the console and saves the Cost Explorer report.
5. **The weights prefill:** after PR 2, at any time before the cold-start phase.

## Open questions for the owner

1. The OIDC trust of the CI role (`sub`, `ref`, `repository`, a custom `aud`). Decide before the CI work.
2. Mountpoint for S3 as a third weight path in the cold-start phase. Only if the owner wants the measurement.
3. Three open questions of the handoff of 2026-12-10 stay open: rendered charts or a HelmRelease, the TLS certificate, and the token limit (fail open or `failClosed`).

## Not verified

- If a GPU quota of 0 lowers the spot placement scores.
- If the `terraform_validate` hook of `pre-commit-terraform` runs `terraform init -backend=false` by itself.
- If `aws_budgets_budget` sets resource tags in the current AWS provider (v6.75.0 was the latest on 2026-12-11).
- How fast vLLM loads safetensors through Mountpoint.

## Traps

- `default_tags` do not reach the root disk of an instance. Set the tags on `root_block_device`.
- Some costs do not carry a tag: part of the data transfer, and the public IPv4 charge can show as "No tag key".
- A cost allocation tag key shows up to 24 hours after the first tagged resource, and the activation takes up to 24 hours more.
- ECR tags are immutable, so each push needs a new tag.
- An S3 endpoint policy, if one comes later, must allow the ECR layer bucket `prod-us-east-1-starport-layer-bucket`.
- `account` makes the state bucket, so it starts with a local state. Run `terraform init -migrate-state` after the first apply. Never commit `*.tfstate`.
- No nightly `down` exists yet. If `network` stays up, it costs about $3.80 a day. Destroy it at the end of each session.
- Never put an account ID, an email, your IP or an API key in `config/`, in a log or in a PR. The repo is public.

## Sandbox traps

- Run git with `GIT_CONFIG_GLOBAL=/dev/null`. The sandbox has no `gh`. Use the GitHub MCP tools.
- A new AWS API on a `*.api.aws` host needs a proxy rule and an `aws_auth` rule.
- On a `403` for a public host, stop and ask the owner. Read [`docs/agents/sandbox-network.md`](../../../../docs/agents/sandbox-network.md).

## Suggested skills

- `aws-networking`, `aws-iam`, `aws-storage`, `aws-compute`, `aws-billing-and-cost-management`: for the review of each component.
- `terragrunt-skill` is not needed: the lab uses plain Terraform with `config-builder`.
- `tdd`: start each component from a check that fails.
- `pr`: for the PR body.
- `asd-ste100`: required before you finish a change.
