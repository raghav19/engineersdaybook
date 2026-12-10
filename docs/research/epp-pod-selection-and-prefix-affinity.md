# How the endpoint picker selects a vLLM pod, and how a chat session stays on its prefix cache

Question: In the GPU inference lab (`code/gpu-inference/`), how does the endpoint picker (EPP) of the InferencePool select the vLLM pod for each request? Which metric decides? How does one chat session stay on the pod that has its prefix in the KV cache? What must rung 7 (prefix-aware routing over 2 pods) set and measure?

Related: [keda-llm-inference-autoscaling](keda-llm-inference-autoscaling.md): its section "How the InferencePool joins the gateway, the EPP and vLLM" has four [unverified] statements. This note checks them in the section "Check of the old [unverified] statements".

Related: [gpu-inference-stack](gpu-inference-stack.md): GIE v1.6.2, the llm-d-router EPP and the `prefix-cache-scorer` README.

Related: [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): the `AIGatewayRoute` to `InferencePool` rule and the ExtProc filter order.

Related: [vllm-prefix-cache-vs-anthropic-prompt-caching](vllm-prefix-cache-vs-anthropic-prompt-caching.md): the vLLM prefix cache, its block edge and the hit metric.

Research date: 2026-12-10.

Evidence tags: [src] a source file, a README or an example manifest in a GitHub repo at a tag or a commit that I opened. [repo] a file in this repo. [inference] my conclusion from the facts above it. [unverified] I opened no primary source for it.

Versions read:

- `llm-d/llm-d-router` tag `v1.1.0` (commit `16d145f`, 2026-12-04). "LR" means `https://github.com/llm-d/llm-d-router/blob/v1.1.0/`.
- `envoyproxy/ai-gateway` tag `v1.3.0` (commit `d63bb19`). "AG" means `https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/`.
- `kubernetes-sigs/gateway-api-inference-extension` tag `v1.6.2`. "GIE" means `https://github.com/kubernetes-sigs/gateway-api-inference-extension/blob/v1.6.2/`.
- `vllm-project/vllm` tag `v0.35.0`. "V" means `https://github.com/vllm-project/vllm/blob/v0.35.0/`.
- `llm-d/llm-d` at commit `b6d85b7` (2026-12-09), the folder `guides/optimized-baseline` only. "LD" means `https://github.com/llm-d/llm-d/blob/b6d85b7/`.

Blocked hosts: none in this session. I used only `github.com`. I did not try `llm-d.ai`, because the KEDA note reports it as blocked.

## Short answer

- Yes. `spec.endpointPickerRef` of the InferencePool names the EPP Service. Envoy calls it over gRPC `ext_proc` for each request. The EPP returns one `ip:port` in the header `x-gateway-destination-endpoint`. Envoy then sends the request straight to that pod IP.
- No single metric decides. The EPP adds the weighted scores of three scorers and picks the highest total. The chart default weights are queue 2, KV cache use 2 and prefix match 3.
- The prefix score does not come from a vLLM metric. The EPP keeps its own index of the prompts that it sent to each pod. It predicts the cache of each pod from that routing history.
- The prefix scorer alone keeps a long chat on its pod while the load of the two pods is similar. A pod with a longer waiting queue and a much higher KV cache use can lose the session. The new pod then computes the full history again. An optional session-affinity scorer or filter can pin a session by a header.

## 1. The wiring: gateway, EPP and pod

- Envoy AI Gateway adds one `ext_proc` HTTP filter for each InferencePool. The gRPC target is the cluster `envoy.clusters.endpointpicker_<pool>_<ns>_ext_proc`. Its DNS name is `<endpointPickerRef.name>.<ns>.svc`, and its port is `endpointPickerRef.port.number`, or 9002 when the port is not set (AG [`internal/extensionserver/inferencepool.go`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/internal/extensionserver/inferencepool.go)) [src].
- The EPP cluster is `STRICT_DNS` with TLS, and Envoy does not check the EPP certificate (same file) [src]. The EPP serves TLS by default (`--secure-serving` default `true`, LR [`pkg/epp/server/options.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/server/options.go)) [src].
- The filter sends the request headers, the request body, the response headers and the response body to the EPP. The body mode is `FULL_DUPLEX_STREAMED` by default. The InferencePool annotation `aigateway.envoyproxy.io/processing-body-mode: buffered` changes it to `BUFFERED` (same file) [src].
- The filter sets `MessageTimeout` to 300 s and `FailureModeAllow` to `false` (same file) [src].
- The pool cluster is an `ORIGINAL_DST` cluster with `use_http_header: true` and the header `x-gateway-destination-endpoint`. Envoy Gateway does no EDS for it (AG [`internal/extensionserver/post_cluster_modify.go`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/internal/extensionserver/post_cluster_modify.go)) [src]. So Envoy connects straight to the `ip:port` that the EPP sets. The connect timeout is 10 s [src].
- The EPP sets the header `x-gateway-destination-endpoint` and the same value in the dynamic metadata namespace `envoy.lb` (LR [`pkg/epp/handlers/request.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/handlers/request.go), [`pkg/epp/metadata/consts.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/metadata/consts.go)) [src].
- The protocol allows a comma list of endpoints for retries. The EPP returns 503 when no endpoint is ready, and 429 when it drops a request (GIE [`docs/proposals/004-endpoint-picker-protocol/README.md`](https://github.com/kubernetes-sigs/gateway-api-inference-extension/blob/v1.6.2/docs/proposals/004-endpoint-picker-protocol/README.md)) [src]. The default `max-score-picker` returns 1 endpoint (`DefaultMaxNumOfEndpoints = 1`, LR [`pkg/epp/framework/plugins/scheduling/picker/common.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/scheduling/picker/common.go)) [src].
- `failureMode`: the InferencePool v1 field accepts `FailOpen` and `FailClose`, with the default `FailClose` (GIE [`api/v1/inferencepool_types.go`](https://github.com/kubernetes-sigs/gateway-api-inference-extension/blob/v1.6.2/api/v1/inferencepool_types.go)) [src]. Envoy AI Gateway v1.3.0 does not read the field. It always writes `FailureModeAllow: false`. A grep for `FailureMode` in AG finds no read of the pool field [src]. So the gateway always fails closed, also with `failureMode: FailOpen` [inference].
- EPP ports in v1.1.0: gRPC 9002, gRPC health 9003, metrics 9090 (LR `pkg/epp/server/options.go`) [src].

## 2. The metrics

- The EPP scrapes `http://<pod-ip>:<target-port>/metrics` of each pool pod. The plugin is `metrics-data-source` (LR [`pkg/epp/framework/plugins/datalayer/source/metrics/README.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/datalayer/source/metrics/README.md)) [src].
- The scrape interval is `--refresh-metrics-interval`, with a default and minimum of 50 ms. The plugin parameter `interval` can make it longer. `--metrics-staleness-threshold` is 2 s by default (LR `pkg/epp/server/options.go`) [src].
- The `core-metrics-extractor` maps these vLLM metrics (LR [`pkg/epp/framework/plugins/datalayer/extractor/metrics/factories.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/datalayer/extractor/metrics/factories.go)) [src]:

| EPP value | vLLM metric | Used by |
|---|---|---|
| Waiting queue | `vllm:num_requests_waiting` | `queue-scorer` |
| Deferred queue | `vllm:num_requests_kv_fetch_by_stage{stage="in_progress"}` | Load accounting |
| Running requests | `vllm:num_requests_running` | Other scorers and filters |
| KV cache use | `vllm:kv_cache_usage_perc` | `kv-cache-utilization-scorer` |
| LoRA adapters | `vllm:lora_requests_info` | `lora-affinity-scorer` |
| Block size, GPU block count, prefix match unit | labels `block_size`, `num_gpu_blocks`, `prefix_match_unit` of `vllm:cache_config_info` | `approx-prefix-cache-producer` (auto-tune) |
| CPU offload capacity | label `cpu_kv_cache_size_tokens` of `vllm:kv_offload_config_info` | `approx-prefix-cache-producer` (auto-tune) |

- vLLM v0.35.0 defines all these names: `vllm:num_requests_running`, `vllm:num_requests_waiting`, `vllm:num_requests_kv_fetch_by_stage`, `vllm:kv_cache_usage_perc`, `vllm:prefix_cache_queries`, `vllm:prefix_cache_hits`, `vllm:lora_requests_info` and `vllm:cache_config_info` (V [`vllm/v1/metrics/loggers.py`](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/v1/metrics/loggers.py)), and `vllm:kv_offload_config_info` (V `vllm/distributed/kv_transfer/kv_connector/v1/offloading/metrics.py`) [src].
- `vllm:cache_config_info` has one label for each field of `CacheConfig`, so it carries `block_size`, `num_gpu_blocks` and `prefix_match_unit` (V [`vllm/config/cache.py`](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/config/cache.py), `metrics_info`) [src].
- `vllm:kv_cache_usage_perc` is `1 - free blocks / total blocks`. Cached blocks that no request uses stay in the free queue (V `vllm/v1/core/block_pool.py`, `get_usage`) [src]. So a large warm prefix cache does not raise the KV cache use. Only the blocks of running requests do [inference].
- The two counters appear with the suffix `_total`: `vllm:prefix_cache_queries_total` and `vllm:prefix_cache_hits_total`. The vLLM tests read these names (V `tests/v1/core/prefix_cache/test_hybrid_prefix_cache_hit_rate.py`) [src]. Both count tokens.

## 3. The decision: filters, scorers, picker

- With no config file, the EPP uses `queue-scorer` (weight 2), `kv-cache-utilization-scorer` (weight 2) and `prefix-cache-scorer` (weight 3), and adds `max-score-picker` (LR [`pkg/epp/config/loader/defaults.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/config/loader/defaults.go)) [src]. The Helm chart `default-plugins.yaml` has the same three scorers and weights (LR `config/charts/routerlib/templates/_config.yaml`) [src].
- A scorer in a config without a `weight` gets weight 1.0 (`DefaultScorerWeight`, same `defaults.go`) [src].
- The Envoy AI Gateway v1.3.0 example deploys `ghcr.io/llm-d/llm-d-router-endpoint-picker:main` with a config that lists the three scorers with no weights. So the example runs with weights 1, 1 and 1 (AG [`examples/inference-pool/base.yaml`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/examples/inference-pool/base.yaml)) [src]. The example config has no `flowControl` gate. In LR v1.1.0 the gate `flowControl` is off by default (`cmd/epp/runner/runner.go`) [src].
- The default profile has no filter (`defaults.go`) [src].
- What each default scorer reads (LR `pkg/epp/framework/plugins/scheduling/scorer/*`) [src]:
  - `queue-scorer`: `vllm:num_requests_waiting`. Score = `(maxQ - q) / (maxQ - minQ)` over the candidate pods. All pods get 1.0 when the queues are equal. A pod with no scraped metrics gets no score.
  - `kv-cache-utilization-scorer`: `vllm:kv_cache_usage_perc`. Score = `1 - usage`.
  - `prefix-cache-scorer`: the `PrefixCacheMatchInfo` of the prefix producer. Score = `matchBlocks / totalBlocks` by default (see section 4).
- The total for each pod is the sum of `clamp(score, 0, 1) × weight` over all scorers (LR [`pkg/epp/scheduling/scheduler_profile.go`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/scheduling/scheduler_profile.go), `runScorerPlugins`) [src]. The code does not divide by the sum of the weights.
- `max-score-picker` sorts by total score. It rotates the pods that have the same score (LR `pkg/epp/framework/plugins/scheduling/picker/maxscore/picker.go`) [src].
- So the pod is the one with the highest weighted sum. No single metric decides [inference].

Example with the chart weights (2, 2, 3) and 2 pods. With 2 pods, the queue score is 1.0 or 0.0 when the queues differ [inference from the formula]. Pod A has 90 % of the prompt in its index (prefix score 0.9). Pod B has none.

| Case | Pod A: queue, KV use | Pod B: queue, KV use | Total A | Total B | Pick |
|---|---|---|---|---|---|
| Both queues empty | 0, 0.5 | 0, 0.2 | 2·1 + 2·0.5 + 3·0.9 = 5.7 | 2·1 + 2·0.8 + 0 = 3.6 | A |
| A has 2 waiting | 2, 0.5 | 0, 0.2 | 0 + 1.0 + 2.7 = 3.7 | 2 + 1.6 = 3.6 | A |
| A has 1 waiting, high KV use | 1, 0.7 | 0, 0.2 | 0 + 0.6 + 2.7 = 3.3 | 2 + 1.6 = 3.6 | B |

With the AI Gateway example weights (1, 1, 1), the second case gives A 1.4 and B 1.8, so B gets the request [inference].

## 4. The prefix cache scorer

- The scorer does not hash prompts itself. It reads the match data of a producer, by default `approx-prefix-cache-producer`. The EPP creates that producer with its defaults when the config does not list it (LR [`.../scheduling/scorer/prefix/README.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/scheduling/scorer/prefix/README.md)) [src].
- Scorer parameters: `matchLengthWeight` (default 0.0), `matchLengthScaleTokens` (default 8192), `prefixMatchInfoProducerName` (default `approx-prefix-cache-producer`). With the defaults, score = `matchBlocks / totalBlocks` (same README) [src].

The approximate producer (LR [`.../requesthandling/dataproducer/approximateprefix/README.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/requesthandling/dataproducer/approximateprefix/README.md) and `plugin.go`) [src]:

- It hashes the token IDs of the prompt in blocks of the same size. Each block hash chains to the hash of the block before it. Block 0 chains from a seed of the model name and the cache salt. The last block can be partial (LR `.../dataproducer/prefixhash/hashing.go`).
- After the pick, it records the block hashes of the prompt for the selected pod (`PreRequest`). It does not record the generated text, except for a non-streamed `/v1/completions` request with `indexCompletions: true`. When the response shows that the request never ran, it removes the entries.
- For each candidate pod, it finds the longest chain of matched blocks. That is a prediction from the routing history of the EPP, not a read of the vLLM cache.
- The tokens come from a `token-producer`. The default backend is `estimate`: no tokenizer, about 4 bytes for each pseudo-token. For a chat request it packs the JSON of `tools`, then the role and the content of each message (LR `.../dataproducer/tokenizer/estimate.go`, `tokenizer/README.md`). The `vllm` backend calls the vLLM `/render` endpoints for exact tokens.
- Parameters and defaults:

| Parameter | Default | Meaning |
|---|---|---|
| `autoTune` | `true` | Take the block size and the index size from the pod metrics |
| `blockSizeTokens` | 64 | Block size when no metric is available. The floor is 64. |
| `maxPrefixTokensToMatch` | 131072 | Cap on hashed tokens for each request. 0 with `maxPrefixBlocksToMatch: 0` matches the whole prompt. |
| `maxPrefixBlocksToMatch` | 2048 | Used only when `maxPrefixTokensToMatch` is 0 |
| `lruCapacityPerServer` | 31250 | Index entries for each pod when no metric is available |
| `capacityTiers` | `[hbm, cpu]` | Which KV tiers set the auto-tuned index size |
| `syncCrossReplicaState` | `true` | Share recent hashes between EPP replicas, only with a `CrossReplicaSyncer` such as `redis-syncer` |

- With `autoTune`, the block size is `prefix_match_unit` of `vllm:cache_config_info` when vLLM reports one, else `block_size`, with a floor of 64. The EPP ignores the label value `None` (LR `.../extractor/metrics/extractor.go`, `plugin.go` `blockSizeFor`) [src].
- With `autoTune`, the index size for each pod is `num_gpu_blocks × block_size / router block size`. The CPU offload tier replaces it when it is larger (`plugin.go` `makeserver`) [src]. The index is an LRU for each pod, so old prefixes leave the index when the EPP predicts that the pod cache is full [src].
- A precise mode exists: `precise-prefix-cache-producer`. It subscribes to the ZMQ KV cache events of each vLLM pod and keeps a KV block index. It needs exact tokens (`token-producer` with `backend: vllm` or `passthrough`), and it rejects `estimate` at startup. The scorer must name it in `prefixMatchInfoProducerName` (LR [`.../dataproducer/preciseprefixcache/README.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/requesthandling/dataproducer/preciseprefixcache/README.md)) [src]. vLLM v0.35.0 has the flag `--kv-events-config` (V `vllm/engine/arg_utils.py`) [src].
- In precise mode, an experimental snapshot port can fill the index of a pod from its current cache. It needs vLLM PR #57789 (same README) [src].

EPP restart and EPP replicas:

- The approximate index lives in EPP memory. The cross-replica sync "is not a restart restore" (approximate producer README) [src]. So after an EPP restart, all prefix scores are 0 until new requests fill the index again. The load scorers work after the first scrape [inference].
- EPP replicas do not share routing state by default. Without a `CrossReplicaSyncer`, each replica learns prefixes only from the traffic that it routed, and the hit rate drops in active-active mode (LR [`docs/operations.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/docs/operations.md)) [src].
- In active-passive mode, only the leader serves `ext_proc` (same doc) [src]. GIE defines readiness as "the EPP datastore has synced and the EPP is the elected leader" (GIE protocol doc) [src].

## 5. One chat session on one pod

- Turn N+1 sends the messages of turn N, then the assistant answer, then the new user message. In the `estimate` byte stream, the bytes of turn N are an exact prefix of the bytes of turn N+1 [inference from `estimate.go`].
- The index holds the blocks of the turn N prompt for pod A. The prefix score of A for turn N+1 is about `len(prompt N) / len(prompt N+1)`. The partial last block of turn N does not match. The score goes near 1.0 as the chat grows [inference].
- A prompt shorter than one EPP block is one partial block. Its hash changes in the next turn, so it never matches [inference from `hashing.go`]. For Qwen3.8-27B-FP8, `concepts.md` gives a vLLM block edge of 1,568 tokens [repo]. If `vllm:cache_config_info` reports `block_size` 1568, the EPP block is 1,568 pseudo-tokens, about 6.3 KB of text [inference]. vLLM itself gets no hit below one block, so the loss is small [inference].
- So the prefix scorer alone keeps a long chat on its pod while the loads are similar. It is not a pin. A pod that has a longer waiting queue and a higher KV cache use can lose the session (table in section 3). With the chart weights and 2 pods, pod B wins when `2·(qB − qA) + 2·(kvA − kvB) > 3·(rA − rB)` [inference]. Here q is the queue score, kv the KV cache use and r the prefix score.
- The cost of a move: pod B computes the prefill of the full history. The lab numbers are about 1.6 s for an uncached 10k prompt and about 37 s for 128k on one L40S (`code/gpu-inference/docs/concepts.md`) [repo]. After the move, the index has the longer prompt on B, so B has the better prefix score for the next turns [inference].
- A session-affinity plugin exists in v1.1.0, but no default config uses it (LR [`.../scheduling/scorer/sessionaffinity/README.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/scheduling/scorer/sessionaffinity/README.md)) [src]:
  - `session-affinity-scorer` gives 1.0 to the session pod and 0 to the other pods. Its weight sets the strength.
  - `session-affinity-filter` is a hard pin. It keeps only the session pod while that pod is a candidate.
  - Strategy `encoded_endpoint_header` (default): the EPP writes the header `x-session-token` (base64 of `namespace/name` of the pod) on the response. The client must send it back.
  - Strategy `session_id`: the client sends `x-session-id`. The EPP keeps the binding in memory, with `evictionTtlSeconds` 300 and `evictionSweepSeconds` 10. A new EPP pod loses these bindings [inference].
- The settings for the trade-off between cache affinity and load:
  - The scorer weights.
  - `matchLengthWeight` and `matchLengthScaleTokens` of the prefix scorer. They favor long matches.
  - `prefix-cache-affinity-filter` (LR [`.../scheduling/filter/prefixcacheaffinity/README.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/pkg/epp/framework/plugins/scheduling/filter/prefixcacheaffinity/README.md)) [src]. It keeps only the pods with a prefix score of at least `affinityThreshold` (default 0.80). It opens all pods when the estimated TTFT of the best sticky pod is more than `maxTTFTPenaltyMs` (default 18000) above the best other pod. It estimates TTFT from in-flight tokens and `peakPrefillThroughput` (default 15928 tokens/s). `explorationProbability` is 0 by default.
  - The README of that filter says: do not add a weighted prefix scorer after the filter. It recommends the filter with one load scorer (`token-load-scorer` or `active-request-scorer`) and `max-score-picker` [src].
- The llm-d "optimized-baseline" guide uses `approx-prefix-cache-producer`, `inflight-load-producer`, `prefix-cache-affinity-filter` and `token-load-scorer`, all with their defaults. It says that the 15928 default fits Qwen3-32B on H100 80 GB with TP=2, and that other hardware must measure its own value (LD [`guides/optimized-baseline/router/optimized-baseline.values.yaml`](https://github.com/llm-d/llm-d/blob/b6d85b7/guides/optimized-baseline/router/optimized-baseline.values.yaml)) [src].

## 6. What the lab must set for rung 7

1. Write an explicit `EndpointPickerConfig`. Do not copy the AI Gateway example, because it gives each scorer weight 1 [src]. Start from the chart default: `queue-scorer` 2, `kv-cache-utilization-scorer` 2, `prefix-cache-scorer` 3, `max-score-picker`.
2. Pin the EPP image to `ghcr.io/llm-d/llm-d-router-endpoint-picker:v1.1.0`, not `:main` [inference].
3. Keep `approx-prefix-cache-producer` with `autoTune: true`. Read `vllm:cache_config_info` on a pod and record `block_size`, `num_gpu_blocks` and `prefix_match_unit`. They set the EPP block size and index size.
4. Set `maxPrefixTokensToMatch` above the longest prompt, or set both caps to 0. The default of 131072 pseudo-tokens covers about 512 KB of text [inference].
5. With LMCache in the CPU (rung 6), check that vLLM reports `vllm:kv_offload_config_info`. If not, the producer logs a warning, and the README says to set `lruCapacityPerServer` with `capacityTiers: [cpu]` [src]. Whether the LMCache connector reports this metric is not checked.
6. Run 1 EPP replica, or active-passive. An EPP restart empties the index.
7. `failureMode` has no effect with Envoy AI Gateway v1.3.0. A request fails while no EPP is ready [inference].
8. The ext_proc `MessageTimeout` is 300 s [src]. A request that the EPP flow-control queue holds for longer than that can fail. This matters for ADR 0011, where a cold start can take minutes [inference].
9. The chart requests 8 CPU and 8 GiB for the EPP, with a 16 GiB memory limit (LR `config/charts/routerlib/values.yaml`) [src]. Set smaller requests for the lab system node.
10. Optional second run: add `session-affinity-scorer` with `strategy: session_id` and the header `x-session-id`. Send that header from k6. Compare it with the run without it.
11. Optional third run: the optimized-baseline config, with `peakPrefillThroughput` measured on the L40S.

What to measure:

- The vLLM hit rate of each pod: `rate(vllm:prefix_cache_hits_total[5m]) / rate(vllm:prefix_cache_queries_total[5m])` [src for the names].
- The EPP prediction: the histogram `llm_d_epp_prefix_indexer_hit_ratio`, and the gauge `llm_d_epp_prefix_indexer_size` (LR [`docs/metrics.md`](https://github.com/llm-d/llm-d-router/blob/v1.1.0/docs/metrics.md)) [src]. A large gap between the EPP ratio and the vLLM rate shows that the index is wrong.
- The pod of each turn of each session: log the session header and the Envoy upstream host [inference]. Count the session moves. The EPP flag `--emit-endpoint-scores` adds the scores to the `envoy.lb` metadata (LR `pkg/epp/metadata/consts.go`) [src].
- The TTFT of each turn, and `vllm:num_requests_waiting` and `vllm:kv_cache_usage_perc` of each pod, to see the load difference at a move.
- `llm_d_epp_prefix_cache_affinity_filter_decisions_total{outcome="load_override"}` when the run uses the filter [src].

## Check of the old [unverified] statements

The section "How the InferencePool joins the gateway, the EPP and vLLM" of [keda-llm-inference-autoscaling](keda-llm-inference-autoscaling.md):

| Old statement | Result | Evidence |
|---|---|---|
| The gateway asks the EPP over gRPC `ext_proc`. It then sends the request directly to the pod IP. | True | Section 1 [src] |
| The EPP carries no request traffic. | Wrong | Envoy streams the request body and the response body to the EPP over `ext_proc`. The EPP is not a proxy hop to the pod, but it sees all bodies [src]. |
| The EPP scrapes `/metrics` of each pool member and keeps its prefix index in process memory. | True | Every 50 ms by default [src] |
| After an EPP restart, the prefix scores are 0 until new requests fill the index. The load scorers still work. | True | The README says the sync is not a restart restore [src]. The rest is [inference]. |
| The default prefix scorer predicts the cache from the routing history. A precise mode reads the vLLM KV cache events. | True | Section 4 [src] |
| The usual EPP port is 9002. | True | `DefaultGrpcPort = 9002` and the AI Gateway default [src] |

The old note also says, with [src], that `failureMode: FailClose` is the default. The schema fact is true. This note adds that Envoy AI Gateway v1.3.0 ignores the field and always fails closed.

The old "Not checked" list:

- The EPP image of the AI Gateway v1.3.0 example: `ghcr.io/llm-d/llm-d-router-endpoint-picker:main`, with no `flowControl` gate in its config [src].
- The names of the prefix plugin settings: section 4 [src].
- A session-affinity scorer that reads a session header: yes, section 5 [src].

## Not checked

- The real `block_size`, `num_gpu_blocks` and `prefix_match_unit` labels that vLLM v0.35.0 reports for Qwen3.8-27B-FP8. The lab reads them on Day 3.
- Whether the Qwen3.8 chat template renders turn N as an exact token prefix of turn N+1. A template that removes the reasoning of old turns can change the vLLM hit. The EPP `estimate` stream is not affected [inference].
- Whether the response header `x-session-token` passes through Envoy AI Gateway to the client.
- Whether the LMCache connector reports `vllm:kv_offload_config_info`.
- What Envoy returns to the client when the ext_proc message times out.
- The Envoy Gateway v1.10.0 source. The InferencePool wiring that I read is in the AI Gateway extension server.
