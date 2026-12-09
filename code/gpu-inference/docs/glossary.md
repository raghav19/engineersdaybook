# Glossary

The terms of this project, what each one is, why it matters for TTFT, and when you use it. The last section has the basic math with the numbers of this lab. [The concepts doc](concepts.md) uses the same math on real use cases.

All numbers come from the research note [`gpu-inference-stack.md`](../../../docs/research/gpu-inference-stack.md). Values marked "estimate" are calculations, not measurements. Phases 5 to 10 measure them.

## Latency and load

**Token**:
A piece of a word. The model reads and writes tokens. One token is about 4 characters of English.
Why: all time and cost scale with the number of tokens. When: count tokens, not characters, in every test.

**Context window**:
The maximum number of tokens that one request can hold. Qwen3.8-27B reads 262,144 tokens, and up to 1,000,000 with YaRN.
Why: a longer context needs more GPU memory and more time. When: select a model whose window is equal to or more than your longest prompt.

**TTFT (time to first token)**:
The time from the request to the first output token.
Why: this is the speed that a user feels. It is the main metric of this project. When: measure it at p50 and p95 for each context length.

**TTFO (time to first output token)**:
The time from the request to the first token of the answer. Qwen3.8 writes thinking tokens first when thinking is on. TTFT stops at the first thinking token. TTFO stops at the first answer token.
Why: it is the wait that a user feels when thinking is on. When: measure it on the client, next to TTFT. With thinking off, TTFO equals TTFT.

**ITL (inter-token latency)**:
The time between two output tokens. Some tools call it TPOT (time per output token).
Why: it sets the speed of the text stream after the first token. When: record it. This project does not optimize it.

**Prefill**:
The step where the model reads all the prompt tokens and writes their KV cache.
Why: prefill is most of TTFT for a long prompt. When: make it shorter, or skip it with caching.

**Decode**:
The step where the model writes output tokens, one at a time.
Why: it sets ITL. Memory bandwidth limits it. When: not the focus of this project.

**p50 / p95**:
The value that 50% / 95% of the requests are equal to or less than.
Why: p95 shows the slow requests that users notice. When: report both.

**Concurrency**:
The number of requests that the server processes at the same time.
Why: more concurrency gives more throughput, but each request can wait longer. When: test at 1, 4 and 8.

**Bring-up**:
The time from a pending pod to a ready vLLM pod: node start, image pull, weight load. Minutes, not milliseconds.
Why: it is not TTFT. When: Phase 9 measures it once.

## Number formats

A model is a large set of numbers (the weights). The format sets the bytes for each number. Fewer bytes give less memory and faster math, with a small loss of quality.

**FP32**: 4 bytes. Training only. Do not use it to serve.

**BF16 / FP16**: 2 bytes. The "full quality" format to serve. BF16 keeps the range of FP32 with less precision. Qwen3.8-27B at BF16 needs about 55.6 GB, which does not fit on one 48 GB L40S.

**FP8 (E4M3)**: 1 byte. Native on L40S, L4 and H100. Not native on T4 or A10G. It halves the memory and doubles the math speed, with almost no quality loss. The Qwen3.8-27B-FP8 checkpoint is 30.9 GB.

**INT4 (AWQ, GPTQ)**: half a byte. Use it only when the model does not fit at FP8. The quality loss is larger.

**Weight precision and KV cache precision**: two different settings. The FP8 checkpoint sets the weights. `--kv-cache-dtype fp8` sets the KV cache.

## Memory and cache

**VRAM (GPU memory)**:
The memory on the GPU. L40S: 48 GB (44.7 GiB).
Why: the weights and the KV cache must fit in it. When: do the memory math before you select a model or a context length.

**KV cache**:
The stored result of the prefill: a key and a value for each token in each full-attention layer.
Why: with it, the model does not read the same tokens again. It is the base of all caching. When: always on in vLLM.

**GQA (grouped-query attention)**:
Many query heads share one KV head. Qwen3.8-27B has 24 query heads and only 4 KV heads.
Why: fewer KV heads give a smaller KV cache. When: prefer few KV heads for long context.

**Hybrid attention (Gated DeltaNet)**:
In Qwen3.8-27B, 3 of every 4 layers are Gated DeltaNet layers. They keep a fixed state (146.8 MiB for each sequence), not a KV cache for each token. Only 16 of the 64 layers keep a KV cache.
Why: the KV cache is 4 times smaller than in a model with only full-attention layers. When: prefer it for long context.

**PagedAttention and the block**:
vLLM keeps the KV cache in fixed blocks, like memory pages. For this model a block is 784 tokens with a BF16 KV cache, and 1,568 tokens with an FP8 KV cache (estimate).
Why: a cache hit can start only at a block edge. When: make the shared prefix longer than one block.

**Prefix caching (prompt caching)**:
vLLM keeps the KV cache of a prompt start and uses it again for each request with the same start. On by default in vLLM v0.35.0, also for hybrid models.
Why: a cache hit skips most of the prefill. It is the largest TTFT gain. When: rung 4.

**Shared prefix**:
The part of the prompt that many requests repeat: system prompt, tool definitions, files, earlier turns.
Why: only this part can be a cache hit. When: put the parts that do not change first in the prompt.

**Pre-warm**:
A Job that sends the shared prefix to each new vLLM pod before real traffic.
Why: the first real request is then a cache hit. When: rung 5, after each rollout.

**KV offload (LMCache)**:
LMCache moves KV blocks from VRAM to CPU RAM and loads them back on a hit. For this model it uses `LMCacheMPConnector` and a separate `lmcache server` process.
Why: more cached prefixes than VRAM can hold. This is the small form of Claude's prompt cache. When: rung 6.

**Chunked prefill**:
vLLM cuts a long prefill into parts of `--max-num-batched-tokens` tokens (2048 on an L40S) and mixes them with decode steps.
Why: one long prompt does not stop all other requests. When: rung 2 tunes the chunk size.

**Continuous batching**:
vLLM adds and removes requests from the batch at each step.
Why: high GPU use without long waits. When: always on.

## Models

**Parameters**:
The number of weights. Qwen3.8-27B has about 27.8 billion.
Why: they set the memory and the compute for each token. When: the weights must fit in VRAM at your precision.

**MoE (mixture of experts)**:
Only some weights (the active parameters) work for each token.
Why: the speed of a small model with the memory of a large one. When: not used here. Qwen3.8-27B is dense.

**YaRN**:
A RoPE scaling method that lets the model read more tokens than its native window. For 1M tokens: factor 4.0, `--max-model-len 1000000`.
Why: it is how this model reaches 1M. Static YaRN can lower the quality on short texts. When: only in the 1M session (Phase 10).

**Tool calling**:
The model returns a structured call to a tool, for example "read this file".
Why: OpenCode needs it. When: vLLM flags `--enable-auto-tool-choice --tool-call-parser qwen3_coder`.

**Thinking mode**:
Qwen3.8 writes hidden reasoning tokens before the answer by default.
Why: they delay the first visible token. When: turn it off with `--default-chat-template-kwargs '{"enable_thinking": false}'`.

## GPU on Kubernetes

**NVIDIA device plugin**:
Tells Kubernetes that a node has GPUs, as the resource `nvidia.com/gpu`.
Why: without it, a pod cannot ask for a GPU. When: always.

**Time-slicing**:
Many pods share one GPU and take turns. The memory is not split.
Why: two small pods on one GPU. Each pod must limit its memory with `--gpu-memory-utilization`. When: the time-slicing lab in Phase 7, with Qwen3.5-0.8B.

**MIG**:
Splits a GPU in hardware, with isolated memory. Only on A100, H100 and later.
Why: not on L40S. When: not in scope.

**Karpenter NodePool**:
The rules that tell Karpenter which EC2 types it can start.
Why: Karpenter starts a GPU node when a GPU pod waits, and removes it when the node is empty. When: always.

**Spot**:
Unused EC2 capacity at a discount. AWS can take it back with 2 minutes of notice.
Why: it costs less than on-demand. When: the default for GPU nodes, with on-demand as fallback.

**SOCI snapshotter**:
An AWS containerd plugin that pulls container images faster. Parallel pull mode downloads and unpacks layers at the same time and needs no index. Lazy loading starts the container before the pull ends and needs a SOCI index.
Why: the vLLM image and the model image are large. When: Phase 9. Turn it on with `featureGates.FastImagePull: true` on AL2023.

**Image volume**:
A pod volume made from an OCI image (`volumes[].image`). Stable in Kubernetes 1.36.
Why: it puts the model weights in the pod from ECR, as an image. When: weight path (B) in Phase 9.

**Run:ai model streamer**:
A vLLM load format (`--load-format runai_streamer`) that streams the weights from S3 to the GPU.
Why: weight path (A). On a 32 GiB host, set its `memory_limit`. When: the default weight path.

**EKS Pod Identity**:
Gives a pod an IAM role without keys.
Why: vLLM reads S3 and the ACK controllers call AWS without secrets. When: always.

## Traffic path

**Agent gateway**:
The entry point for agents: authentication, rate limits, MCP and tool traffic. Here: Envoy AI Gateway.

**LLM proxy**:
One OpenAI-compatible URL in front of one or more model servers. Envoy AI Gateway does this job too.

**Gateway API Inference Extension**:
A Kubernetes API (`InferencePool`) that sends LLM requests to an endpoint picker, which selects the pod.

**Endpoint picker (EPP)**:
The service that selects the pod for each request. The llm-d router EPP has a `prefix-cache-scorer`.

**Prefix-aware routing**:
The picker sends a request to the pod that already has its prefix in cache.
Why: with 2 pods and round-robin, about half the requests miss the cache. When: rung 7.

**NLB (L4) and ALB (L7)**:
An NLB passes TCP connections and does not read the request. An ALB reads HTTP. AWS WAF attaches only to an ALB, CloudFront or API Gateway, not to an NLB.

## The basic math

The math uses Qwen3.8-27B-FP8 on one L40S. Datasheet values (unverified): FP8 733 TFLOPS dense, BF16 362 TFLOPS dense, 864 GB/s. A real GPU reaches about half of its datasheet TFLOPS, so the math uses **366 TFLOPS for FP8** and **181 TFLOPS for BF16**.

**1. Bits and bytes.** 8 bits = 1 byte. BF16 = 2 bytes. FP8 = 1 byte. INT4 = 0.5 byte.

**2. What a format can hold.** A float has a sign bit, exponent bits (the range) and mantissa bits (the precision).

- FP32: 1 sign, 8 exponent, 23 mantissa bits. Largest value 3.4 × 10^38. About 7 decimal digits.
- FP16: 1 / 5 / 10. Largest value 65,504. About 3 digits.
- BF16: 1 / 8 / 7. The range of FP32. About 2 digits.
- FP8 E4M3: 1 / 4 / 3. Largest value 448. 1 to 2 digits.

FP8 holds only a small range. So each block of 128 × 128 weights stores a scale: real value = FP8 value × scale.

**3. Weight memory** = parameters × bytes.

- BF16: 27.8 × 10^9 × 2 = 55.6 GB. Does not fit in 48 GB.
- FP8 checkpoint: 30.9 GB (some parts stay BF16).

**4. KV cache for each token** = 2 (K and V) × full-attention layers × KV heads × head dim × bytes.

- BF16: 2 × 16 × 4 × 256 × 2 = 65,536 bytes = 64 KiB.
- FP8: 32 KiB.
- 1M tokens: 61 GiB at BF16, 30.5 GiB at FP8.

**5. How much context fits on one L40S.** 44.7 GiB × 0.95 (vLLM memory share) ≈ 42.5 GiB. Minus about 28.8 GiB of weights and about 2 GiB of activations: about 12 GiB for the KV cache.

- FP8 KV: 12 GiB ÷ 32 KiB ≈ 390,000 tokens.
- BF16 KV: about 195,000 tokens.
- Each running sequence also takes 146.8 MiB of Gated DeltaNet state.

**6. Prefill time, the main part of TTFT.** Two costs:

- The weights: 2 × parameters FLOPs for each new token. At FP8: 2 × 27.8 × 10^9 ÷ 366 × 10^12 ≈ **0.15 ms for each new token**.
- The attention: each new token reads all tokens before it in 16 layers. 4 × 16 × 6,144 FLOPs for each pair at BF16 ≈ **0.22 ms for each new token for each 100,000 tokens before it**.

| Prompt | Estimate of prefill |
|---|---|
| 8k, no cache | 1.2 s + 0.07 s ≈ 1.3 s |
| 20k, no cache | 3.0 s + 0.4 s ≈ 3.4 s |
| 128k, no cache | 19 s + 18 s ≈ 37 s |
| 400k, no cache | 60 s + 174 s ≈ 4 min |
| 8k cached + 1k new | 0.15 s + 0.02 s ≈ 0.17 s |
| 128k cached + 1k new | 0.15 s + 0.28 s ≈ 0.43 s |
| 400k cached + 1k new | 0.15 s + 0.87 s ≈ 1.0 s |
| 1M cached + 1k new, 4 GPUs | (0.15 s + 2.2 s) ÷ 4 ≈ 0.6 s, plus the PCIe cost of tensor parallel |

What the table shows:

- Caching gives the largest gain: about 8 times at 8k and 85 times at 128k. FP8 gives 2 times.
- At long context, the attention part grows with the square of the length and becomes most of the cost.
- A cache hit at 400k still costs about 1 s, because each new token reads all 400k cached tokens.

**7. Decode speed.** Each output token reads all weights once: 30.9 GB ÷ 864 GB/s ≈ 36 ms, so about 28 tokens each second.

**8. TTFT budget.** TTFT = network + gateway + queue wait + prefill. After a cache hit the prefill is small, so the network and the gateway become visible. Rung 8 measures the gateway part.

**9. Cost.** Total = hours × price for each hour. Example: g6e.xlarge on-demand ≈ $1.86/h (unverified) × 4 h ≈ $7.4 for each session. Spot costs less.
