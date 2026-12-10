# GPU inference latency ladder on EKS

A lab that serves the open-weight model Qwen3.8-27B-FP8 with vLLM on AWS EKS. It lowers the time to first token (TTFT) one optimization at a time and measures each step. Each step is one **rung** of the **ladder**.

## The problem

A coding agent sends long prompts, and the user waits for the first token. GPU time is expensive. Many speed-ups exist, but you cannot compare them without the same model, the same GPU and the same test.

## What we build

- One model on one GPU type (NVIDIA L40S), with one speed-up added for each rung. A load client on your laptop measures TTFT and TTFO through the public URL, and a Grafana dashboard shows them live.
- Terraform builds the base. Flux applies all the rest from Git, and ACK creates the AWS resources.
- KEDA scales each model from zero, and Karpenter starts spot GPU nodes only while a model needs them.
- One OpenAI-compatible URL serves more than one model.
- The lab is deleted each day and stays inside a $100 budget.

![Architecture of the GPU inference lab](docs/diagrams/architecture.svg)

## Read first

1. [Design](docs/design.md): the parts, how they connect, and the flows.
2. [Plan](docs/plan.md): the build, one day at a time, with a picture for each day.
3. [Glossary](docs/glossary.md): TTFT, TTFO, prefill, FP8, KV cache, with the math of this lab.
4. [Concepts](docs/concepts.md): the path of one request and what each rung changes.
5. [Network](docs/network.md): the VPC, the NAT gateways, the EKS endpoint, the NLB and the timeouts of the load test path.
6. [Front door](docs/front-door.md): the NLB, the Envoy filters and the WAF rules.
7. [Capacity model](docs/capacity-model.md): from the numbers of one pod to the GPUs for 1M users.
8. [ADRs](docs/adr/): the decisions and their reasons.
9. [`CONTEXT.md`](CONTEXT.md): the project words.

The facts and their sources are in the research notes [`gpu-inference-stack.md`](../../docs/research/gpu-inference-stack.md) and [`aws-vpc-eks-lab-facts.md`](../../docs/research/aws-vpc-eks-lab-facts.md).

## Phases

Each phase is one branch and one PR. A phase starts when the phase before it passes its check.

| Phase | Result |
|---|---|
| 1. Research and docs | The research note, glossary, concepts, network doc, diagrams, ADRs. No AWS cost. |
| 2. Kept components and VPC | `account` (state bucket, budget, CI roles), `storage` (weights bucket, ECR), then the VPC alone. |
| 3. EKS, Flux and CI | The cluster, Flux, and the CI job that publishes the OCI artifact. |
| 4. GPU platform | ACK, Karpenter, NodePools, the NVIDIA device plugin, Prometheus and Grafana, a GPU test pod. |
| 5. Baseline serving | Rungs 1 to 3: baseline, chunked prefill, FP8 KV cache. |
| 6. Caching | Rungs 4 to 6: prefix caching, pre-warm, LMCache CPU offload. |
| 7. Routing and gateway | Rungs 7 and 8: prefix-aware routing over 2 pods, gateway overhead. Time-slicing lab. |
| 8. Edge and demo | NLB, API key, token limits, the Coraza WAF filter with the OWASP Core Rule Set, OpenCode through the gateway. |
| 9. Bring-up | SOCI parallel pull, and weights from S3 against weights from a model image. |
| 10. 1M context | One session on 4 × L40S. |
| 11. Write-up | The ladder chart and the measured numbers next to the estimates. |
| 12. Second model | Qwen3.5-9B on an L4 next to the 27B model, behind one URL. Each pool scales on its own. |

Status: Phase 2. The final design and the network are in review.

## Before Phase 2

Do these on your computer, not in the agent sandbox:

1. Ask AWS for a vCPU quota of 52 for "Running On-Demand G and VT instances" and "All G and VT Spot Instance Requests" in us-east-1. A g6e.12xlarge alone has 48 vCPU.
2. Set up an AWS CLI profile for the account.
3. Check the region. [The plan](docs/plan.md#day-0-pick-the-region-and-the-azs) has the two commands.
