# Handoff: GPU inference ladder, Phase 1 done, Phase 2 next

Written on 2026-12-08 at 16:00 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branch, the PR and the AWS account.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, then the project [`README.md`](../../README.md) and [`CONTEXT.md`](../../CONTEXT.md).

## Goal

The owner learns GPU orchestration and inference optimization by building. The lab serves Qwen3.8-27B-FP8 with vLLM on EKS. It lowers the time to first token (TTFT) one rung at a time, up to a 1M-token context. The project README has the phases. The next session does Phase 2: the persistent stack and the VPC.

## State of the work

- Branch `gpu-inference/p1-research`, [PR #587](https://github.com/raghav19/engineersdaybook/pull/587), open. The PR body has the evidence. Do not copy it here.
- Worktree: `.herdr/worktrees/gpu-inference-p1` in the clone.
- Phase 1 is complete. Nothing ran on AWS. The AWS cost is $0.
- Research note: [`docs/research/gpu-inference-stack.md`](../../../../docs/research/gpu-inference-stack.md). It has the sources and the section "Open items".
- Docs: [glossary](../glossary.md), [concepts](../concepts.md), [VPC](../network.md), [diagrams](../diagrams/README.md).
- Decisions with their reasons: [ADRs 0001 to 0006](../adr/).

## Decisions of the owner

Do not offer the other options again without a new reason. The ADRs have the reasons.

| Topic | Choice |
|---|---|
| Model | Qwen3.8-27B-FP8 for all rungs (ADR 0001) |
| GPU | g6e.xlarge (1 × L40S) for the ladder, fallback g6e.2xlarge. g6e.12xlarge (4 × L40S) for one 1M session. Spot first. |
| System node | One t4g.medium, on-demand |
| Autoscaler | Karpenter only. No Cluster Autoscaler (ADR 0002). |
| Tools | Terraform for the foundation only. Flux, ACK and Kustomize overlays for all the rest (ADR 0005). |
| Flux source | OCIRepository. A GitHub Actions job publishes the artifact to GHCR. |
| Rung switch | One commit for each rung (ADR 0006) |
| Lifecycle | `just up` and `just down` each day. The S3 bucket, ECR and the budget stay (ADR 0003). |
| Network | One region (us-east-1), 3 AZs, 1 NAT, S3 gateway endpoint. NLB with your IP only, then agentgateway. No WAF (ADR 0004). |
| Weights | Measure both paths: S3 with the Run:ai streamer, and an OCI model image with SOCI |
| Budget | $100 cap. Alerts at $50 and $80. |
| Phases | A chain. One branch and one PR for each phase. The next phase starts after the check of the last phase passes. |
| Research | Research only the facts that the task uses. Keep subagent research narrow. |

## Phase 2 steps

The plan of each phase is not in the repo. These are the steps for Phase 2. Make a new worktree from `main` after PR #587 merges: `git worktree add -b gpu-inference/p2-vpc .herdr/worktrees/gpu-inference-p2`.

1. `infra/persistent`: the S3 bucket, the ECR repositories (vLLM image, model image) and AWS Budgets. → check: the `terraform apply` output, and the owner accepts the alert email subscription.
2. `infra/cluster`, the VPC part only: the subnets, the IGW, 1 NAT in AZ a, the S3 gateway endpoint and the subnet tags. [`network.md`](../network.md) has the CIDRs and the tags. → check: `aws ec2 describe-route-tables` shows `0.0.0.0/0` to the NAT and the S3 prefix list to the endpoint. A temporary EC2 instance in a private subnet gets to huggingface.co.
3. `just down`. → check: only the S3 bucket and the ECR repositories stay.
4. Write `learning-records/p2-vpc.md`. Add the new terms to the glossary.

## Owner steps before Phase 2

The owner does these on the host. The agent sandbox has no AWS credentials.

1. Ask AWS for a vCPU quota of 52 in us-east-1. Ask for it on "Running On-Demand G and VT instances" and on "All G and VT Spot Instance Requests".
2. Set up an AWS CLI profile for the account.

## Not verified

- The L40S datasheet values, the g6e and t4g prices, and the us-east-1 NAT rate. The sandbox proxy blocked the hosts. Check them from the host.
- These items need a test in the lab:
  - FP8 on L40S for this model.
  - The 1,568-token cache block with FP8 KV.
  - Pod Identity credentials for the streamer.
  - SOCI with an image volume.
- All TTFT numbers in the docs are estimates. Phase 11 puts the measured value next to each one.

## Traps for the later phases

The research note has the sources for each item.

- ACK cannot create the IAM roles of its own controllers. Terraform must create them. The IAM controller also needs `iam:CreateServiceLinkedRole` for spot, and the node role needs an EKS access entry.
- Pin the GPU AMI to v20261112. The NVIDIA toolkit in v20261119 can break GPU pods.
- On g6e.xlarge (32 GiB host RAM), set the `memory_limit` of the Run:ai streamer.
- If AWS gives less than 48 vCPU, the 1M row cannot use g6e.12xlarge.
- `just down` must run in the order of ADR 0005, or the VPC delete fails.

## Sandbox traps

- `~/.gitconfig` is not readable in the sandbox. Run git with `GIT_CONFIG_GLOBAL=/dev/null`. The local config has the user name and email.
- The sandbox has no `gh`. Use the GitHub MCP tools.
- The Mermaid check is in `.herdr/tools/mmd/check.mjs` (git ignores it): `node .herdr/tools/mmd/check.mjs <files>`. Do not run `npm install` in `/tmp`. The 512 MB tmpfs gets full.
- The draw.io diagrams came from Python scripts in a scratch folder. A reboot clears that folder. To change a diagram, edit the `.drawio` file. Then export the SVG and PNG again.
- New research hosts in `.devcontainer/policy/agent.yaml` stay a local edit. Do not commit them.

## Suggested skills

- `aws-networking` and `aws-containers`: for the VPC, and later for EKS and Karpenter.
- `aws-iam`: for the ACK controller roles and the bucket policy.
- `gitops-knowledge`: from Phase 3, for the Flux manifests. Use the `flux-schema-catalog` MCP tools for the field names.
- `pr`: for each phase PR.
- `asd-ste100`: required before you finish a change.
- `writing-for-agents`: before you edit the README.
