# vLLM prefix caching compared with Anthropic prompt caching

Question: Is the prefix cache of vLLM in the GPU inference lab (`code/gpu-inference/`) the same as the prompt caching that Claude Code uses? What is different?

Related: [gpu-inference-stack](gpu-inference-stack.md): vLLM caches prefixes of hybrid models by default, and the KV size of each token.
Related: [keda-llm-inference-autoscaling](keda-llm-inference-autoscaling.md): the EPP prefix index and what a scale-down does to the cache.
Related: [epp-pod-selection-and-prefix-affinity](epp-pod-selection-and-prefix-affinity.md): how the EPP predicts the prefix cache of each pod, and the counter names `vllm:prefix_cache_hits_total` and `vllm:prefix_cache_queries_total`.

Research date: 2026-12-10.

Evidence tags: [doc] a docs page that was opened. [unverified] no primary source was opened.

## Sources

- The Anthropic facts come from `shared/prompt-caching.md` of the `claude-api` skill that Claude Code 2.1.337 bundles [doc]. The live page is the Prompt Caching row of that skill's `shared/live-sources.md`. The sandbox did not open the live page.
- The vLLM facts come from [gpu-inference-stack](gpu-inference-stack.md) and from `code/gpu-inference/docs/concepts.md`.

## The same technique

Both reuse the KV cache of a prompt prefix that is byte-identical to an earlier prompt. The model then computes only the tokens after the prefix. A change of one byte stops the match for all the content after it.

## Anthropic prompt caching

- A request starts caching with `cache_control: {"type": "ephemeral"}` on a block, or with one `cache_control` field at the top level (automatic caching). One request can have 4 breakpoints at most [doc].
- TTL: 5 minutes (default) or 1 hour (`"ttl": "1h"`). Each read resets the timer [doc].
- Price: a write costs 1.25× the base input price (5-minute TTL) or 2× (1-hour TTL). A read costs about 0.1×. On Claude Opus 5.5 a read costs 0.05× ($0.20/MTok) [doc].
- The minimum prefix is 512 to 4096 tokens, by model. A shorter prefix does not cache, and the API gives no error [doc].
- The cache is separate for each workspace on the Claude API, and never shared across organizations [doc].
- `usage.cache_read_input_tokens` and `usage.cache_creation_input_tokens` show the hits and the writes [doc].

## Differences in the lab

| Topic | vLLM in the lab | Anthropic |
|---|---|---|
| Start | Automatic for each request | `cache_control` |
| Lifetime | Until vLLM evicts the blocks (LRU) | 5-minute or 1-hour TTL |
| Price | GPU memory only | Write 1.25× or 2×, read about 0.1× |
| Unit | One KV block. A hit starts at a block edge: 1,568 tokens for Qwen3.8-27B-FP8 with an FP8 KV cache (`concepts.md`). | A minimum prefix length |
| Sharing | All users of one pod | One workspace |
| Routing for hits | The EPP prefix scorer (rung 7) | Inside the service |
| Hit metric | `vllm:prefix_cache_hits` | `cache_read_input_tokens` |

- One vLLM pod shares its cache across all users. A timing difference can show that another user sent the same prefix. vLLM has a `cache_salt` request field to keep caches apart [unverified].
