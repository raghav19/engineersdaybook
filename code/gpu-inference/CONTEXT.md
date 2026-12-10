# GPU inference latency ladder

A lab on AWS EKS that serves an open-weight LLM with vLLM and lowers the time to first token one optimization at a time. Each optimization is one rung of the ladder. `just up` creates the lab and `just down` destroys it each day, to keep the cost low.

## Language

**TTFT (time to first token)**:
The time from the moment the client sends a request to the moment it gets the first output token. The main metric of the project.
_Avoid_: latency (too wide), response time

**TTFO (time to first output token)**:
The time from the request to the first token of the answer, after the thinking tokens. With thinking off, TTFO equals TTFT.
_Avoid_: time to answer

**Rung**:
One row of the ladder: a vLLM or gateway setting that adds to all the rows before it. Each rung is one Kustomize overlay `platform/vllm/overlays/rung-N`.
_Avoid_: step, level, experiment

**Ladder**:
The table of TTFT results for all rungs, one column for each context length.
_Avoid_: benchmark (the ladder is the result, the load client makes it)

**Load client**:
The program on your laptop that sends the test prompts of one rung through the NLB, and records TTFT, TTFO and the network floor.
_Avoid_: bench Job (the lab has no load Job in the cluster)

**Network floor**:
The TTFT of a 1-token prompt with `max_tokens: 1`. It is the part of TTFT that the internet and the gateway add. Each run records it.
_Avoid_: baseline (rung 1 is the baseline)

**Cold TTFT**:
The TTFT of a request to a pool with zero pods. It holds the full bring-up.
_Avoid_: cold start

**Shared prefix**:
The start of a prompt that many requests repeat: the system prompt, the tool definitions and the files. Prefix caching stores its KV cache once.
_Avoid_: system prompt (only one part of it), context

**Cache hit**:
A request whose prefix vLLM finds in its KV cache, in GPU memory or through LMCache in CPU RAM. Only the new tokens get a prefill.
_Avoid_: warm request

**Pre-warm**:
A Job that sends the shared prefix to each new vLLM pod before real traffic, so the first real request is a cache hit.
_Avoid_: warm-up (vLLM uses that word for CUDA graph capture)

**Bring-up**:
The time from a pending pod to a ready vLLM pod: node start, image pull and weight load. It is not part of TTFT.
_Avoid_: cold start (people use it for both bring-up and an uncached TTFT)

**Foundation**:
What Terraform builds. It holds the VPC, the EKS cluster, the system node group and the core EKS add-ons. It also holds the IAM roles of the ACK controllers, and Flux.
_Avoid_: infra (too wide)

**Platform**:
What Flux applies from the OCI artifact on top of the foundation: ACK resources, Karpenter, NodePools, add-ons, vLLM and the jobs.
_Avoid_: cluster config

**Persistent stack**:
The S3 bucket, the ECR repositories and the budget. They stay when `just down` destroys the daily stack.

**Daily stack**:
The foundation and the platform. `just up` creates it and `just down` destroys it each day.

**Phase**:
One unit of work in the build plan, with its own branch, PR and exit check. A phase can take more than one day.
_Avoid_: day, sprint
