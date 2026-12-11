# GPU orchestration and inference optimization on EKS

A lab that serves the open-weight model Qwen3.8-27B-FP8 with vLLM on AWS EKS. It has two goals:

- Lower the wait for the first token of each request, and measure each change.
- Run a GPU node only while a model needs it.

## The problem

A coding agent sends long prompts: the system prompt, the tool definitions, the files and the history. The user waits until the first token comes back. Two metrics measure this wait:

- **TTFT (time to first token)**: the time from the request to the first output token.
- **TTFO (time to first output token)**: the time from the request to the first token of the answer, after the thinking tokens. It is the wait that the user feels. With thinking off, TTFO equals TTFT.

Three facts make the wait hard to lower:

- Most of TTFT is prefill: the GPU reads each prompt token through all layers of the model. A 20k-token turn needs about 3.4 s of prefill on one NVIDIA L40S. The wait grows with the prompt.
- GPU time is expensive. A GPU node must run only while a model needs it. But a new node needs minutes before it can serve.
- Many optimizations exist. You cannot compare them without the same model, the same GPU and the same test.

## The solution

The lab lowers TTFT and TTFO at each layer of the request path. It adds one optimization at a time, on the same model, GPU and test. A load client on your laptop measures TTFT and TTFO after each one, through the public URL, on the same path as a user. A Grafana dashboard shows them live. The docs call each optimization a **rung**.

| # | Layer | Optimization | Expected effect (estimate) |
|---|---|---|---|
| 1 | GPU memory | FP8 weights (the baseline) | The model needs 30.9 GB, not 55.6 GB. It fits on one 48 GB L40S. |
| 2 | Scheduler | Chunked prefill | A 128k-token prefill stops other users for about 0.3 s at a time, not 37 s. |
| 3 | GPU memory | FP8 KV cache | The KV cache holds about 390k tokens, not 195k. |
| 4 | KV cache | Prefix caching | Turn 2 of a 20k-token session needs 0.05 to 0.3 s, not 3.4 s. |
| 5 | KV cache | Pre-warm | The first user of a new pod saves about 1.1 s. |
| 6 | KV cache | CPU offload with LMCache | A 64k-token prefix loads from CPU RAM in about 0.09 s. A new prefill needs about 14 s. |
| 7 | Routing | Prefix-aware routing over 2 pods | Mean TTFT goes from about 1.8 s to about 0.36 s. |
| 8 | Gateway | Gateway overhead | Measures what the gateway and the WAF filter add. Expect a few milliseconds. |

[The concepts doc](docs/concepts.md#each-optimization-with-a-use-case) has the math for each number. The write-up puts the measured value next to each estimate.

The GPU orchestration under these optimizations:

- KEDA scales each model from zero. Karpenter starts spot GPU nodes only while a model pod waits, and deletes a node when it is empty.
- Phase 9 measures the bring-up of a new pod: SOCI parallel pull, and weights from S3 against weights from a model image. Bring-up is not part of TTFT.
- Terraform builds the base. Flux applies all the rest from Git, and ACK creates the AWS resources.
- One OpenAI-compatible URL serves more than one model.
- `just up` creates the lab each day, and `just down` deletes it. The lab stays inside a $100 budget.

![Architecture of the GPU inference lab](docs/diagrams/architecture.svg)

## Read first

1. [Design](docs/design.md): the parts, how they connect, and the flows.
2. [Plan](docs/plan.md): the build, one day at a time, with a picture for each day.
3. [Glossary](docs/glossary.md): TTFT, TTFO, prefill, FP8, KV cache, with the math of this lab.
4. [Concepts](docs/concepts.md): the path of one request and what each optimization changes.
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
| 5. Baseline serving | Optimizations 1 to 3: baseline, chunked prefill, FP8 KV cache. |
| 6. Caching | Optimizations 4 to 6: prefix caching, pre-warm, LMCache CPU offload. |
| 7. Routing and gateway | Optimizations 7 and 8: prefix-aware routing over 2 pods, gateway overhead. Time-slicing lab. |
| 8. Edge and demo | NLB, API key, token limits, the Coraza WAF filter with the OWASP Core Rule Set, OpenCode through the gateway. |
| 9. Bring-up | SOCI parallel pull, and weights from S3 against weights from a model image. |
| 10. 1M context | One session on 4 × L40S. |
| 11. Write-up | A chart of TTFT and TTFO for each optimization, and the measured numbers next to the estimates. |
| 12. Second model | Qwen3.5-9B on an L4 next to the 27B model, behind one URL. Each pool scales on its own. |

Status: Phase 2. The final design and the network are in review.

## Before Phase 2

Do these on your computer, not in the agent sandbox:

1. Ask AWS for a vCPU quota of 52 in us-east-1, for on-demand (`L-DB2E81BA`) and for spot (`L-3819A6DF`). A g6e.12xlarge alone has 48 vCPU. Karpenter tries spot first, so the lab needs both. The approval can take some days.

   ```sh
   export AWS_PROFILE=admin
   aws service-quotas request-service-quota-increase --region us-east-1 \
     --service-code ec2 --quota-code L-DB2E81BA --desired-value 52
   aws service-quotas request-service-quota-increase --region us-east-1 \
     --service-code ec2 --quota-code L-3819A6DF --desired-value 52
   ```

   Check: this command shows the two requests with the status `PENDING`, `CASE_OPENED` or `APPROVED`.

   ```sh
   aws service-quotas list-requested-service-quota-change-history --region us-east-1 \
     --service-code ec2 --query 'RequestedQuotas[].[QuotaCode,DesiredValue,Status]' --output table
   ```

   If AWS opens a support case, reply with the use case text in [the handoff](docs/handoff/gpu-inference-phase1-review-2026-12-11.md#the-quota-increase-pr-1).
2. Set up an AWS CLI profile for the account.
3. Check the region. [The plan](docs/plan.md#day-0-pick-the-region-and-the-azs) has the two commands.
