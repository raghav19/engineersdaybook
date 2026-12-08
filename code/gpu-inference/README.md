# GPU inference latency ladder on EKS

A lab that serves the open-weight model Qwen3.8-27B-FP8 with vLLM on AWS EKS. It lowers the time to first token (TTFT) one optimization at a time and measures each step. Each step is one **rung** of the **ladder**. The goal is TTFT in milliseconds for a coding-agent prompt, through caching, up to a 1M-token context.

![Path of one request](docs/diagrams/traffic-path.svg)

## Read first

1. [Glossary](docs/glossary.md): each term (TTFT, prefill, FP8, KV cache, prefix caching) and the basic math with the numbers of this lab.
2. [Concepts](docs/concepts.md): the path of one request, each optimization with a use case and its formula, and how large providers serve 1M context.
3. [VPC](docs/vpc.md): the network that the lab runs in.
4. [ADRs](docs/adr/): the decisions and their reasons.
5. [`CONTEXT.md`](CONTEXT.md): the project words.

The facts and their sources are in the research note [`gpu-inference-stack.md`](../../docs/research/gpu-inference-stack.md).

## How the lab works

- **Terraform** builds the foundation: the VPC, EKS, a small system node and Flux.
- **Flux** applies everything else from an OCI artifact that CI publishes. **ACK** (AWS Controllers for Kubernetes) creates the AWS resources that the add-ons need.
- **Karpenter** starts the GPU nodes (g6e, NVIDIA L40S) on spot, and removes them when they are empty.
- `just up` creates the lab and `just down` destroys it each day. Only an S3 bucket, the ECR repositories and the budget stay.

## Phases

Each phase is one branch and one PR. A phase starts when the phase before it passes its check.

| Phase | Result |
|---|---|
| 1. Research and docs | The research note, glossary, concepts, VPC doc, diagrams, ADRs. No AWS cost. |
| 2. Persistent stack and VPC | S3, ECR, the budget, then the VPC alone. |
| 3. EKS, Flux and CI | The cluster, Flux, and the CI job that publishes the OCI artifact. |
| 4. GPU platform | ACK, Karpenter, NodePools, the NVIDIA device plugin, a GPU test pod. |
| 5. Baseline serving | Rungs 1 to 3: baseline, chunked prefill, FP8 KV cache. |
| 6. Caching | Rungs 4 to 6: prefix caching, pre-warm, LMCache CPU offload. |
| 7. Routing and gateway | Rungs 7 and 8: prefix-aware routing over 2 pods, gateway overhead. Time-slicing lab. |
| 8. Edge and demo | NLB, API key, OpenCode through the gateway. |
| 9. Bring-up | SOCI parallel pull, and weights from S3 against weights from a model image. |
| 10. 1M context | One session on 4 × L40S. |
| 11. Write-up | The ladder chart and the measured numbers next to the estimates. |

Status: Phase 1.

## Before Phase 2

Do these on your computer, not in the agent sandbox:

1. Ask AWS for a vCPU quota of 52 for "Running On-Demand G and VT instances" and "All G and VT Spot Instance Requests" in us-east-1. A g6e.12xlarge alone has 48 vCPU.
2. Set up an AWS CLI profile for the account.
