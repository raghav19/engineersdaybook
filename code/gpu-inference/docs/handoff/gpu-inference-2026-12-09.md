# Handoff: GPU inference ladder, the plan and the Envoy AI Gateway front door done, Day 1 next

Written on 2026-12-09 at 21:10 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branch, the PR and the AWS account.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, then the project [`README.md`](../../README.md) and [`CONTEXT.md`](../../CONTEXT.md).
Earlier handoff: [`gpu-inference-2026-12-08.md`](gpu-inference-2026-12-08.md). Its Phase 2 steps are now in [the plan](../plan.md).

## Goal

The owner learns GPU orchestration and inference optimization by building. The lab serves Qwen3.8-27B-FP8 with vLLM on EKS and lowers the time to first token (TTFT) one rung at a time. The owner builds it securely in a 6-day course: Day 1 is the VPC. This session made the plan, the design and the front door. Nothing ran on AWS.

## State of the work

- Branch `gpu-inference/p2-vpc`. The PR is in the `docs/handoff.md` entry of this document. The PR body has the evidence. Do not copy it here.
- Worktree: `.herdr/worktrees/gpu-inference-p2` in the clone.
- The AWS cost is $0.
- The docs:
  - [Plan](../plan.md): the 6 days, the cost table, the Day 0 region check, the Day 1 VPC refresher and steps, the open questions.
  - [Design](../design.md): the problem, the parts and the flows.
  - [Front door](../front-door.md): the NLB, the Envoy filter chain, the policy sketches, the WAF rules and the Day 5 traps.
  - [Diagrams](../diagrams/README.md): the architecture, one picture for each day, the request path and the front door.
- Decisions with their reasons: [ADRs 0001 to 0010](../adr/). ADR 0009 was deleted, because ADR 0010 replaced it.
- Research notes (in `docs/research/`):
  - [`aws-vpc-eks-lab-facts.md`](../../../../docs/research/aws-vpc-eks-lab-facts.md): the VPC and EKS facts for Day 1.
  - [`envoy-ai-gateway-inference-and-waf.md`](../../../../docs/research/envoy-ai-gateway-inference-and-waf.md): the gateway, the token limits, the Coraza filter and the front-door settings.
  - [`llm-mcp-guardrails-upstream.md`](../../../../docs/research/llm-mcp-guardrails-upstream.md): the upstream work on guardrails for LLM and MCP traffic.
  - [`waf-and-dos-placement-in-kubernetes.md`](../../../../docs/research/waf-and-dos-placement-in-kubernetes.md): the CNCF guidance on where to put a WAF.
  - [`aws-edge-protection-nlb.md`](../../../../docs/research/aws-edge-protection-nlb.md): Shield Standard, where AWS WAF attaches, CloudFront timeouts.
  - [`agentgateway-security-policies.md`](../../../../docs/research/agentgateway-security-policies.md): the agentgateway and Solo.io facts, and the Coraza connectors.

## Decisions of the owner

Do not offer the other options again without a new reason. The ADRs and the research notes have the reasons. The decisions of the earlier handoff still apply, except where this table changes them.

| Topic | Choice |
|---|---|
| Course | 6 days. Day 1 is the VPC. Day 2 is EKS, Flux, ACK and the weights. Days 3 to 6 add the rungs (the plan). |
| Order of work | The docs first, then the Day 1 build |
| Tools | Terraform for the foundation. Flux applies all the rest, and ACK makes the AWS resources (ADR 0005). |
| System node | t4g.large, on-demand (ADR 0007) |
| Metrics | Prometheus and Grafana in the cluster, with TTFT and TTFO panels (ADR 0007). TTFO is the time to the first output token, after the thinking tokens. |
| Second model | Qwen3.5-9B on an L4 in Phase 12, behind the same URL (ADR 0008) |
| Budget | Stay inside $100 |
| Gateway | Envoy AI Gateway v1.3.0 on Envoy Gateway v1.10.0. Not agentgateway (ADR 0010). |
| WAF | The official `coraza-proxy-wasm` 0.6.0 with the OWASP Core Rule Set, in Envoy. Detection mode first, then blocking. No custom WAF code, no license. |
| Edge | One L7 hop. An internet-facing NLB, its security group allows only your IP, the client IP is kept, Shield Standard. No ALB, no CloudFront, no Global Accelerator (ADR 0004). |
| Not in scope | Prompt guards, MCP, and the design for a public API at scale. The owner does these later in a separate workflow. |

## Next steps

1. Merge the PR of this branch. → check: the PR is merged.
2. The owner does the owner steps below. → check: the quota request shows "approved", and `aws sts get-caller-identity` works on the host.
3. Day 1: do steps 1 to 9 of [the plan](../plan.md#day-1-the-vpc). → check: the checks of each step, then the SSM test instance reaches the internet through the NAT and S3 through the endpoint.
4. Before Day 5: the owner answers open question 8 (the TLS certificate and the API keys). → check: the plan has the answer.

## Other work that depends on this lab

- The part 3 MCP handoff [`agentgateway-aws-spiffe-2026-12-09.md`](../../../mcp-sandbox/part-3-mcp-guardrails/docs/handoff/agentgateway-aws-spiffe-2026-12-09.md) plans the MCP gateway on the agentgateway of this lab. ADR 0010 replaces agentgateway in this lab with Envoy AI Gateway. The owner did not approve the part 3 design, so it stays open for its own session. That session selects one of two options: part 3 on Envoy AI Gateway, or its own agentgateway next to Envoy AI Gateway.

## Owner steps before Day 1

The owner does these on the host. The agent sandbox has no AWS credentials.

1. Ask AWS for a vCPU quota of 52 in us-east-1, for "Running On-Demand G and VT instances" and "All G and VT Spot Instance Requests".
2. Set up an AWS CLI profile for the account.
3. Run the region and AZ check of [Day 0](../plan.md#day-0-pick-the-region-and-the-azs).
4. Run the price commands in [the cost section](../plan.md#cost) of the plan. The sandbox could not get the prices.

## Open questions

The list is in [the plan](../plan.md#open-questions). It asks about 6 or 5 days, the NAT type, the ACK install and an IP limit on the EKS API. It also asks about the write role of the weights copy, flow logs, and the TLS certificate and API keys. Question 7 (Global Accelerator) is closed.

## Not verified

- All prices in the plan. The AWS price hosts were blocked.
- Nothing in the front door ran in a cluster. The 4 traps in [the front door](../front-door.md#traps-to-check-on-day-3) need a test on Day 5.
- `AIGatewayRoute` is not in the schema catalog. Its fields come from the v1.3.0 source and examples.
- The memory of the system node with the gateways, the rate limit service and Redis. Day 4 checks it.
- The latency and the memory of the Coraza filter on long prompts. Rung 8 measures them.

## Traps

- The AWS Load Balancer Controller ignores the source ranges of the NLB when client IP preservation is off. It is off by default for `ip` targets.
- Envoy AI Gateway puts its filter before the first Wasm filter. `filterOrder` cannot move the WAF in front of it.
- The recommended Coraza config rejects bodies over 128 KiB. The front door overrides it.
- `coraza-proxy-wasm` 0.6.0 is a zip file. CI must push the `.wasm` file to ECR as an OCI image.
- Version pins must be at least two weeks old. On 2026-12-09, Envoy AI Gateway v1.3.0 (2026-11-18) and Envoy Gateway v1.10.0 (2026-11-06) pass.

## Sandbox traps

- Run git with `GIT_CONFIG_GLOBAL=/dev/null`. The sandbox has no `gh`. Use the GitHub MCP tools.
- The diagrams came from two Python scripts in a scratch folder (`gen_arch.py` and `gen_front.py`). A reboot clears that folder. To change a diagram, edit the `.drawio` file. Then export the SVG and run `just diagram-png`.
- The research hosts `*.solo.io` and `www.cncf.io` in `.devcontainer/policy/agent.yaml` are local edits of the owner. Do not commit them.
- `aws.amazon.com`, `b0.p.awsstatic.com` and the AWS price API are blocked. Ask the owner to run price commands on the host.

## Suggested skills

- `aws-networking` and `aws-iam`: for Day 1.
- `aws-containers` and `gitops-knowledge`: from Day 2. Use the `flux-schema-catalog` MCP tools for the field names.
- `pr`: for each phase PR.
- `asd-ste100`: required before you finish a change.
