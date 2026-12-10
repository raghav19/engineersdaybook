# How the lab lowers the time to first token

## The idea

- Most of TTFT is prefill: the GPU reads each prompt token through all layers. A 20k-token coding-agent turn needs about 3.4 s of prefill on one L40S (estimate).
- A coding agent sends almost the same prompt on each turn. The system prompt, tools and files stay the same, and a few new tokens come at the end. If the GPU keeps the KV cache of that start, it reads only the new tokens. The same turn then needs about 0.2 s.
- Each optimization in this lab gives more cache hits, a cheaper prefill, or less waiting. The optimizations are chunked prefill, FP8, prefix caching, pre-warm, CPU offload and prefix-aware routing.
- The gateway and the network add a few milliseconds. They become visible only after the cache makes the prefill small.
- At 1M tokens, no GPU makes an uncached prefill fast. Only a cache hit can be near 1 s.

All numbers here are estimates from [the glossary math](glossary.md#the-basic-math), for Qwen3.8-27B-FP8 on one L40S. The phases measure them.

## The picture

![Request flow: your laptop to a vLLM pod](diagrams/request-flow.svg)

## The cast

On your laptop:

- **OpenCode**: the coding agent that sends the requests.
- **Load client** (from Day 3): sends the test prompts through the NLB and records TTFT, TTFO and the network floor. It uses the path of a user, so the internet round trip is in the numbers ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)).

At the edge of AWS:

- **NLB** (from Day 3): passes TCP from your IP to the gateway. It does not read the request.

In the cluster:

- **Envoy AI Gateway**: checks the API key and runs the Coraza WAF filter. It gives one OpenAI-compatible URL, and sends each request to the pod that the endpoint picker selects.
- **Endpoint picker**: scores each pod by how much of the prompt prefix it has in cache, and by its load.
- **InferencePool**: the set of vLLM pods for one model.
- **vLLM pod**: runs the model on one L40S. It keeps the KV cache in GPU memory.
- **LMCache server**: a second process next to vLLM that keeps more KV blocks in CPU RAM.
- **Karpenter**: starts a GPU node when a vLLM pod waits, and removes it when the node is empty.

In AWS storage:

- **S3 and ECR**: hold the weights, the vLLM image and the model image.

## The flow in phases

### Once: bring-up of a vLLM pod

```mermaid
flowchart LR
  pod[vLLM pod pending] --> karp[Karpenter starts g6e spot]
  karp --> pull[SOCI pulls the vLLM image]
  pull --> load[weights from S3 or the model image]
  load --> ready[vLLM ready]
  ready --> warm[pre-warm Job sends the shared prefix]
```

Bring-up takes minutes and is not part of TTFT. The pre-warm Job at the end fills the cache, so the first real request is a hit. Phase 9 measures each step.

### Each request

```mermaid
sequenceDiagram
  participant C as OpenCode
  participant G as Envoy AI Gateway
  participant P as Endpoint picker
  participant V as vLLM pod
  participant K as KV cache (GPU, CPU)
  C->>G: prompt (shared prefix + new tokens)
  G->>P: which pod?
  P-->>G: the pod with the longest cached prefix
  G->>V: request
  V->>K: look up the prefix blocks
  K-->>V: hit until block edge N
  V->>V: prefill only the tokens after N
  V-->>C: first token (TTFT ends here)
```

The picker selects the pod that already holds the prefix. vLLM finds the cached blocks, in GPU memory or through LMCache in CPU RAM, and computes only the rest. A hit can start only at a block edge (1,568 tokens with an FP8 KV cache).

### While the pods run

```mermaid
sequenceDiagram
  participant V as vLLM pod
  participant G as GPU KV cache
  participant L as LMCache (CPU RAM)
  V->>G: store blocks of a new prefix
  G->>L: GPU full: move old blocks to CPU
  L-->>G: hit on an old prefix: load blocks back
  L->>L: CPU full: drop the least recently used
```

GPU memory holds about 390k tokens of FP8 KV. When it is full, LMCache keeps older blocks in CPU RAM and loads them back on a hit. That is much faster than a new prefill.

## Lifetimes

- **KV blocks in GPU memory**: until vLLM needs the space for newer blocks, or until the pod stops.
- **KV blocks in CPU RAM (LMCache)**: until the LMCache server needs the space, or until the pod stops.
- **All cache**: lost at each pod restart, spot interruption or rollout. The pre-warm Job fills it again.
- **GPU node**: until Karpenter sees it empty, or until `just down`.

## Why the design looks like this

### One 27B model on L40S

- A larger model makes each gain larger in milliseconds. On 27B, a 20k turn needs about 3.4 s without cache and 0.2 s with cache. On a 9B model, it needs about 1 s and 0.07 s.
- Qwen3.8-27B-FP8 (30.9 GB) does not fit on a 24 GB L4, so every rung uses the L40S.
- One L40S holds about 390k tokens of FP8 KV. 1M tokens (30.5 GiB of KV) need the 4 GPUs of a g6e.12xlarge.
- It calls tools well, which OpenCode needs. See [ADR 0001](adr/0001-one-27b-model-on-l40s-for-every-rung.md).

### L4 first, then L7, and a WAF filter

- An NLB works at layer 4: it passes TCP and does not read the request.
- Envoy AI Gateway works at layer 7. It must, because prefix-aware routing reads the prompt.
- AWS WAF attaches to an ALB, CloudFront or API Gateway, not to an NLB. So the lab does not use AWS WAF.
- The WAF is the official Coraza Wasm filter with the OWASP Core Rule Set. It runs inside Envoy, so it is not a second hop. See [ADR 0010](adr/0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md).
- A security group that allows only your IP blocks the internet at the NLB. An API key in the gateway checks each request. See [ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md).

### Two weight paths

- (A) S3 + Run:ai streamer: vLLM streams the safetensors files from S3 to the GPU. SOCI does not apply, because the weights are not an image.
- (B) Model image in ECR + SOCI parallel pull + image volume: the weights are an OCI image, so SOCI pulls them in parallel. Lazy loading gives little gain, because vLLM reads every byte at start.
- Phase 9 measures both. No source shows SOCI with an image volume yet, so (B) is a test.

## Each optimization with a use case

The glossary gives two base costs. The weights cost **0.15 ms for each new token**. The attention costs **0.22 ms for each new token for each 100k tokens before it**.

### Prefill and TTFT

- Use case: OpenCode sends a 20k-token turn: system prompt, tools, files, history.
- Formula: TTFT ≈ network + gateway + queue + new tokens × 0.15 ms + attention.
- Numbers: 20,000 × 0.15 ms = 3.0 s, plus 0.4 s of attention ≈ 3.4 s.

### Chunked prefill (rung 2)

- Use case: one user sends 128k uncached tokens while another user waits for the next token of an answer.
- Formula: longest stall ≈ chunk size × 0.15 ms.
- Numbers: one 128k prefill without chunks blocks the GPU for about 37 s. With the default chunk of 2,048 tokens, each step takes about 0.3 s, and the other user gets a token between steps.

### FP8 weights and FP8 KV cache (rungs 1 and 3)

- Use case: fit the model and long context on one 48 GB GPU.
- Formula: weights = parameters × bytes. KV for each token = 2 × 16 × 4 × 256 × bytes.
- Numbers: BF16 weights need 55.6 GB and do not fit. FP8 weights need 30.9 GB. The FP8 KV cache halves each token to 32 KiB, so about 390k tokens fit instead of 195k.

### Prefix caching (rung 4)

- Use case: turn 2 of an OpenCode session resends the same 20k tokens plus 300 new tokens.
- Formula: prefill tokens = total − cached, rounded to the block edge.
- Numbers: 300 × 0.15 ms ≈ 0.05 s. With the block edge every 1,568 tokens, up to 1,567 more tokens are computed again: up to 0.24 s more. So expect 0.05 to 0.3 s, against 3.4 s.

### Cache hit rate

- Use case: 10 OpenCode turns in one session.
- Formula: mean TTFT = h × T_hit + (1 − h) × T_miss, where h is the hit rate.
- Numbers: with T_hit = 0.2 s and T_miss = 3.4 s, h = 0.9 gives 0.52 s. h = 0.5 gives 1.8 s.

### Pre-warm (rung 5)

- Use case: a new vLLM pod starts at 09:00. The first user arrives at 09:01 with the usual 8k system prompt and tools.
- Formula: time saved = prefill of the shared prefix, once for each new pod.
- Numbers: 8k uncached ≈ 1.3 s. After pre-warm ≈ 0.17 s. The first user saves about 1.1 s.

### KV room and concurrency

- Use case: 4 users, each with a 128k-token repo context.
- Formula: users × tokens × 32 KiB ≤ about 12 GiB.
- Numbers: 4 × 128k × 32 KiB = 16 GiB: does not fit, so a user waits or a cache is dropped. With a shared 100k prefix and 28k of private tokens each: (100k + 4 × 28k) × 32 KiB = 6.5 GiB: fits. A shared prefix is stored once.

### KV offload to CPU RAM with LMCache (rung 6)

- Use case: 10 repos of 64k tokens each = 640k tokens, more than the 390k that GPU memory holds.
- Formula: load-back time = KV bytes ÷ PCIe bandwidth. Recompute time = prefill of the same tokens.
- Numbers: 64k × 32 KiB = 2 GiB. Over PCIe Gen4 (about 25 GB/s, estimate): about 0.09 s. A new prefill of 64k: about 14 s. g6e.xlarge has 32 GiB of RAM, so LMCache can use about 12 GiB of it.

### Prefix-aware routing (rung 7)

- Use case: 2 vLLM pods. Round-robin sends turn 2 of a session to the other pod half of the time.
- Formula: round-robin hit rate ≈ 1 ÷ number of pods.
- Numbers: round-robin, h ≈ 0.5: mean TTFT ≈ 1.8 s. Prefix-aware, h ≈ 0.95: ≈ 0.36 s.

### Load and queueing

- Use case: users send uncached 10k prompts at 0.5 requests each second.
- Formula: utilization ρ = arrival rate × service time. Waits grow fast when ρ goes near 1.
- Numbers: service time 1.6 s gives ρ = 0.8, so p95 grows. With cache hits the service time is 0.17 s and ρ = 0.09.

### Time-slicing (lab)

- Use case: 2 pods of Qwen3.5-0.8B (1.77 GB each) share one L40S.
- Formula: when both pods are busy, each gets about half of the compute.
- Numbers: TTFT about doubles under contention. The memory is not split, so each pod must set `--gpu-memory-utilization`.

### Gateway overhead (rung 8)

- Use case: the same cached request through a plain `HTTPRoute` to the vLLM Service, and through the `AIGatewayRoute` with its filters. Both go through the NLB. Measure it with the WAF filter and without it.
- Formula: overhead = TTFT through the `AIGatewayRoute` − TTFT through the plain route.
- Numbers: expect a few milliseconds. It is visible only because the cached prefill is small.

### 1M context (Phase 10)

- Use case: a 1M-token context on g6e.12xlarge, tensor parallel 4.
- Formula: same costs, divided by 4 GPUs, plus the tensor-parallel traffic over PCIe.
- Numbers: uncached, about 5 minutes. Cached with 1k new tokens, about 0.6 s plus the PCIe cost.

## How large providers serve 1M context

The sources are in the research note [`gpu-inference-stack.md`](../../../docs/research/gpu-inference-stack.md). This section does not say how any one provider works inside, unless that provider published it.

1. **An uncached 1M prompt is slow everywhere.** A paper measured 30 minutes for an 8B model on one A100. Fast TTFT at 1M comes from a cache hit.
2. **Prompt caching.** Anthropic's docs: the cache lives 5 minutes (or 1 hour), and each hit refreshes it. A hit needs an identical prefix: tools, then system, then messages. The docs say TTFT improves for long documents and give no number. Your rung 4 is the same idea on one GPU.
3. **Tiered KV cache.** GPU memory, then CPU RAM, then disk or remote storage. Mooncake (Moonshot AI), LMCache and llm-d do this. Your rung 6 is the small form.
4. **KV-aware routing across a fleet.** The same session goes to the machine that holds its cache. llm-d reports about 2 times faster TTFT than round-robin. Your rung 7 is the small form.
5. **Separate prefill and decode pools.** Prefill GPUs send the KV cache to decode GPUs over a fast network (DistServe, NVIDIA Dynamo, llm-d).
6. **Context parallel prefill.** Ring attention splits one long prompt across many GPUs. vLLM has `--prefill-context-parallel-size`. It needs fast links between GPUs. L40S has none, so it is out of scope.
7. **Smaller KV for each token.** GQA, DeepSeek MLA (93.3% smaller), FP8 KV, and hybrid layers like the Gated DeltaNet layers of this model.
8. **Sparse attention.** Each new token reads only part of the context: DeepSeek sparse attention, MInference (up to 10 times faster prefill).
9. **Hardware.** Accelerators with much memory and fast links. On an AWS page, Anthropic's Head of Compute says that almost a million Trainium2 chips train and serve Claude.

## The names

See [the glossary](glossary.md) for each term, and [`CONTEXT.md`](../CONTEXT.md) for the project words (rung, ladder, shared prefix, pre-warm, bring-up).

## Where each part is in the repo

- vLLM rungs: `platform/vllm/overlays/rung-N` (Phase 5 to 7).
- Envoy Gateway, Envoy AI Gateway and the endpoint picker: `platform/addons/envoy-ai-gateway` (Phase 7).
- Pre-warm Job: `platform/jobs` (Phase 6). The load client runs on your laptop.
- The diagram source: [`diagrams/gpu-inference.drawio`](diagrams/gpu-inference.drawio), page `request-flow`.

## What comes next

Read [the network doc](network.md) for the network that these parts run in.
