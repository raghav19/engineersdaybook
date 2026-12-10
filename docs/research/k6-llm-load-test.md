# Grafana k6 as the load client for LLM streaming: SSE, executors, percentiles and remote write

Question: Can Grafana k6 be the load client of the GPU inference lab (`code/gpu-inference/`, ADR 0012)? Can it time the first SSE event (TTFT) and the first answer token (TTFO) of `/v1/chat/completions` with `stream: true`? Which executors give a ramp, a spike and steady sessions? How do p50, p95, p99 and p99.9 get to Prometheus by remote write? What are the limits of one machine, and what do the distributed options need? Does an official LLM guide exist?

Research date: 2026-12-10.

Evidence tags: [src] a source file or a release on GitHub that was opened. [doc] a docs page that was opened. [issue] a GitHub issue that was opened. [inference] a conclusion from the opened sources, not a statement in them. [unverified] no primary source was opened.

Hosts that were blocked from the sandbox: grafana.com (`CONNECT tunnel failed, response 403`) and prometheus.io (not on the allowlist). The k6 docs were read from `grafana/k6-docs`, folder `docs/sources/k6/next`, commit [`1888bdc`](https://github.com/grafana/k6-docs/tree/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next) (2026-12-08). This folder is the source of `grafana.com/docs/k6/latest/`. It can be ahead of the latest release. The Grafana Cloud k6 docs and the Grafana blog were not read.

## Versions

| Item | Version | Date | Source |
|---|---|---|---|
| k6 | v2.4.0 | 2026-11-12 | [release](https://github.com/grafana/k6/releases/tag/v2.4.0) [src] |
| xk6-sse (`k6/x/sse`) | v0.2.0, built on `go.k6.io/k6/v2` v2.0.0 | 2026-09-12 | [release](https://github.com/phymbert/xk6-sse/releases/tag/v0.2.0) [src] |
| k6-operator | v1.7.0 | 2026-10-15 | [releases](https://github.com/grafana/k6-operator/releases) [src] |
| vLLM | v0.35.0 | — | [releases](https://github.com/vllm-project/vllm/releases) [src] |
| Prometheus | v3.16.0 | — | [releases](https://github.com/prometheus/prometheus/releases) [src] |

## 1. Read the SSE stream event by event

### Native k6 cannot do it

- `k6/http` gives the response only after the full body is read. `Params.responseType` has three values: `text`, `binary` and `none` ([params.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/javascript-api/k6-http/params.md)) [doc]. No value gives a stream.
- `k6/experimental/streams` has only `ReadableStream`. Its example reads a file from `k6/experimental/fs`. The page does not connect it to an HTTP response ([streams](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/javascript-api/k6-experimental/streams/_index.md)) [doc].
- The JavaScript API docs show no global `fetch` ([javascript-api](https://github.com/grafana/k6-docs/tree/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/javascript-api)) [doc].
- The k6 team closed the SSE issue [grafana/k6#746](https://github.com/grafana/k6/issues/746) as "not planned" on 2025-11-05. The closing comment: "Instead of developing a new built-in feature for this specific use case, we have decided to recommend and support the existing community extension, xk6-sse". It says that the extension works locally and on Grafana Cloud k6 [issue].

### xk6-sse is the supported path

- `phymbert/xk6-sse` is a **community** extension, not an official one. The registry lists it with the import `k6/x/sse`: v0.1.10 and v0.1.11 in `registry.yaml`, v0.2.0 in `registry-v2.yaml` ([k6-extension-registry `e391a15`](https://github.com/grafana/k6-extension-registry/tree/e391a15b5c388e6e5e559be9a496c77b86b80ca9)) [src].
- Because it is in the registry, k6 v1.2.0 or later loads it by **automatic extension resolution**. You write `import sse from 'k6/x/sse'` and run `k6 run`. You do not build a binary with xk6. Automatic resolution works only for official and community extensions, not for output extensions, and not for a script from stdin ([run](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/extensions/run/_index.md)) [doc]. `K6_AUTO_EXTENSION_RESOLUTION=false` turns it off [doc].
- API: `sse.open(url, params, (client) => { client.on('open' | 'event' | 'error', fn) })`. `params` takes `method`, `body`, `headers`, `tags`, `jar` and `timeout`. An event has `id`, `name`, `data` and `comment`. `client.close()` ends the stream ([README](https://github.com/phymbert/xk6-sse/blob/cabdb99a4ff4fe4992c1d10c03fa3fb0390a714b/README.md), [sse.go](https://github.com/phymbert/xk6-sse/blob/cabdb99a4ff4fe4992c1d10c03fa3fb0390a714b/sse.go)) [src].
- The extension emits the counter `sse_event`. It writes `http_req_sending` as the time from the request start to the response headers, and `http_reqs` and `http_req_duration` at the end of the stream ([sse.go](https://github.com/phymbert/xk6-sse/blob/cabdb99a4ff4fe4992c1d10c03fa3fb0390a714b/sse.go), `pushSSEMetrics`) [src].
- The README has an OpenAI example, `llm.js`, from the llama.cpp server bench. It sends `stream: true` and `stream_options.include_usage`. It records the time to the first event as the Trend `llm_emit_first_token_second` ([README](https://github.com/phymbert/xk6-sse/blob/cabdb99a4ff4fe4992c1d10c03fa3fb0390a714b/README.md)) [src].

### Behavior of xk6-sse that changes the numbers

From [sse.go `cabdb99`](https://github.com/phymbert/xk6-sse/blob/cabdb99a4ff4fe4992c1d10c03fa3fb0390a714b/sse.go) [src]:

- `sse.open` **blocks** the VU until the stream ends. So one VU holds one stream at a time.
- Each `sse.open` makes a **new `http.Transport`**. The code has the comment "it would be more interesting to allow reusing the transport across iterations". So each request opens a new TCP and TLS connection [src]. This contradicts ADR 0012, which says that the client keeps its connections open. Each TTFT from xk6-sse holds a TCP and TLS handshake [inference].
- The extension sets the TLS ALPN to `http/1.1` only. It never uses HTTP/2 [src].
- The parser fires one event for each blank line. A comment line (`: keep-alive`) gives an event with an empty `data` and a set `comment` [src]. The script must skip events with an empty `data` [inference].

### What `res.timings.waiting` measures

- `timings.waiting` is the "time spent waiting for server response". The metric `http_req_waiting` is "a.k.a. time to first byte, or TTFB" ([response](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/javascript-api/k6-http/response/_index.md), [metrics reference](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/metrics/reference.md)) [doc].
- vLLM v0.35.0 returns a Starlette `StreamingResponse` for a streaming chat completion ([api_router.py](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/entrypoints/openai/chat_completion/api_router.py)) [src]. Starlette sends `http.response.start` (the status and the headers) **before** it reads the first chunk of the generator ([responses.py](https://github.com/encode/starlette/blob/master/starlette/responses.py), `stream_response`) [src].
- vLLM sends its first `data:` chunk (the `role` delta with empty `content`) when the first engine output arrives, in the same loop as the first token ([serving.py](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/entrypoints/openai/chat_completion/serving.py), `first_iteration`) [src].
- Thus `timings.waiting` is **not** a valid TTFT for SSE from vLLM. The headers can come before the prefill ends. Also, `k6/http` cannot see the first event, because it waits for the full body [inference]. A proxy (Envoy, an ext_proc filter) can hold the headers. That is not checked [unverified].
- vLLM has `--sse-keep-alive-interval` (default 0, off). When it is on, vLLM sends an SSE comment line while the stream is idle, also during the queue and the prefill ([cli_args.py](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/entrypoints/common/cli_args.py)) [src]. With it on, the first SSE event is not the first token [inference].

### TTFT and TTFO in vLLM fields

- The stream delta has `content` and `reasoning`. vLLM renamed the old `reasoning_content` to `reasoning` ([generate/base/protocol.py](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/entrypoints/generate/base/protocol.py) `DeltaMessage`, [chat_completion/protocol.py](https://github.com/vllm-project/vllm/blob/v0.35.0/vllm/entrypoints/openai/chat_completion/protocol.py)) [src].
- TTFT = time to the first event with a non-empty `data` that is not `[DONE]`. TTFO = time to the first event whose `delta.content` is not empty. With a reasoning parser on, the thinking tokens come in `delta.reasoning` [inference].
- Two clocks are possible with xk6-sse: from before `sse.open` (holds the new TLS handshake and the upload), or from the `open` event (after the headers) [inference]. TODO: compare both clocks with the server TTFT of vLLM on one rung to select one.

## 2. Executors for the three shapes

From the scenario docs ([open-vs-closed](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/scenarios/concepts/open-vs-closed.md), [arrival-rate-vu-allocation](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/scenarios/concepts/arrival-rate-vu-allocation.md), [dropped-iterations](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/scenarios/concepts/dropped-iterations.md), [executors](https://github.com/grafana/k6-docs/tree/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/scenarios/executors)) [doc]:

- **Closed model** (`constant-vus`, `ramping-vus`): a VU starts its next iteration only when the last one ends. A slow server lowers the arrival rate. The docs call this "coordinated omission".
- **Open model** (`constant-arrival-rate`, `ramping-arrival-rate`): k6 starts `rate` iterations in each `timeUnit` (default `1s`). The response time does not change the arrival rate.
- `constant-vus`: `vus` (default 1), `duration` (required). `ramping-vus`: `stages` (required), `startVUs` (default 1), `gracefulRampDown` (default `30s`).
- `constant-arrival-rate`: `duration`, `rate` and `preAllocatedVUs` are required. `maxVUs` defaults to `preAllocatedVUs`. `ramping-arrival-rate`: `stages` and `preAllocatedVUs` are required. It also has `startRate`, `timeUnit` and `maxVUs`.
- k6 makes `preAllocatedVUs` before the scenario starts. If the target needs more, k6 adds VUs up to `maxVUs`. The docs say "you probably don't need `maxVUs`" and say to pre-allocate. Formula from the docs: `preAllocatedVUs = [median_iteration_duration * rate] + constant_for_variance`.
- When no VU is free, the executor does not start the iteration. It adds 1 to the counter `dropped_iterations`. Drops at the start mean too few VUs. Drops later can mean that the server became slow. You can put a threshold on `dropped_iterations`.

Mapping to the lab shapes [inference]:

| Shape | Executor | Note |
|---|---|---|
| Gradual ramp | `ramping-arrival-rate` | Open model: the request rate does not drop when TTFT grows. |
| Burst (spike) | `ramping-arrival-rate` with a short stage to a high `target` | Pre-allocate VUs for the peak: `sse.open` blocks, so VUs ≈ rate × stream duration. |
| Steady concurrent sessions | `constant-vus` | One VU is one session with one open stream. Closed model: this is concurrency, not a rate. |

## 3. Trend metrics, percentiles and thresholds

- `new Trend(name, isTime)` makes a custom metric. `isTime: true` marks the values as times ([trend](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/javascript-api/k6-metrics/trend/_index.md)) [doc].
- `summaryTrendStats` (`--summary-trend-stats`, `K6_SUMMARY_TREND_STATS`) sets the stats of the end-of-test summary. Default: `avg,min,med,max,p(90),p(95)`. Any percentile is valid, for example `p(99.9)` and `p(99.99)` ([options reference](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/k6-options/reference.md), "Summary trend stats") [doc]. For p50, use `med` or `p(50)` [inference].
- A Trend threshold takes `avg`, `min`, `max`, `med` and `p(N)`, with N from 0 to 100, for example `p(99.99)`. A value outside that range stops the test before it runs. `abortOnFail` stops the test when the threshold fails. `delayAbortEval` delays that check. `metric{tag:value}` sets a threshold on a sub-metric ([thresholds](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/thresholds.md)) [doc].

## 4. Prometheus remote write output

### k6 deprecates the output

- k6 v2.4.0 deprecates the built-in `experimental-prometheus-rw` and `influxdb` outputs. They still work but log a warning. k6 plans to remove them in v3. The release recommends the `opentelemetry` output ([v2.4.0](https://github.com/grafana/k6/releases/tag/v2.4.0), PR #6665) [src]. The warning is in [outputs.go](https://github.com/grafana/k6/blob/v2.4.0/internal/cmd/outputs.go) [src].
- The docs page at `1888bdc` does not show the deprecation yet [doc].

### `experimental-prometheus-rw` (k6 v2.x)

From [prometheus-remote-write.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/results-output/real-time/prometheus-remote-write.md) [doc]:

- Run: `K6_PROMETHEUS_RW_SERVER_URL=http://localhost:9090/api/v1/write k6 run -o experimental-prometheus-rw script.js`. The URL default is `http://localhost:9090/api/v1/write`.
- Names: prefix `k6_`. A Counter becomes `k6_*_total`. A Rate becomes the gauge `k6_*_rate`.
- A Trend has two modes:
  - **Default:** one gauge for each stat in `K6_PROMETHEUS_RW_TREND_STATS` (stats `count`, `sum`, `min`, `max`, `avg`, `med`, `p(x)`). The **default is `p(99)` only**. `p(90),p(95),max` gives `k6_*_p90`, `k6_*_p95` and `k6_*_max`. The docs say that you cannot aggregate these percentile gauges.
  - **Native histogram:** `K6_PROMETHEUS_RW_TREND_AS_NATIVE_HISTOGRAM=true` sends each Trend as one histogram `k6_*`. Query it with `histogram_quantile()`. The page says to start Prometheus 2.40 or later with `--enable-feature=native-histograms`.
- Other options: `K6_PROMETHEUS_RW_PUSH_INTERVAL` (default `5s`), `K6_PROMETHEUS_RW_LABELS` (static labels, for example a run ID), `K6_PROMETHEUS_RW_STALE_MARKERS` (default `false`), `K6_PROMETHEUS_RW_PROXY`, Basic auth, bearer token, client certificates, SigV4, `K6_PROMETHEUS_RW_TLS_MIN_VERSION` (default `1.3`).
- k6 aggregates the Trend data before it sends it, in both modes.

### Prometheus side

- Prometheus v3.16.0 has `--web.enable-remote-write-receiver` and `--web.enable-otlp-receiver`. Both default to `false` ([command-line/prometheus.md](https://github.com/prometheus/prometheus/blob/v3.16.0/docs/command-line/prometheus.md)) [src].
- The feature flag list of v3.16.0 has no `native-histograms` flag ([feature_flags.md](https://github.com/prometheus/prometheus/blob/v3.16.0/docs/feature_flags.md)) [src]. So the flag on the k6 page is for Prometheus 2.x [inference]. That a v3 receiver stores remote-write native histograms with no flag is not checked [unverified].

### The `opentelemetry` output (the replacement)

- A Trend becomes an OTel `Float64Histogram`. Options: `K6_OTEL_EXPORTER_PROTOCOL` (`grpc` default, or `http/protobuf`), `K6_OTEL_HTTP_EXPORTER_ENDPOINT` (default `localhost:4318`), `K6_OTEL_HTTP_EXPORTER_URL_PATH` (default `/v1/metrics`), `K6_OTEL_EXPORT_INTERVAL` (default `10s`), `K6_OTEL_METRIC_PREFIX` (default empty) ([opentelemetry.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/results-output/real-time/opentelemetry.md)) [doc].
- k6 sets no aggregation view. The OTel Go exporter (v1.46.0 in k6) uses explicit buckets by default. The variable `OTEL_EXPORTER_OTLP_METRICS_DEFAULT_HISTOGRAM_AGGREGATION=base2_exponential_bucket_histogram` selects exponential histograms ([registry.go](https://github.com/grafana/k6/blob/v2.4.0/internal/output/opentelemetry/registry.go), [exporter.go](https://github.com/grafana/k6/blob/v2.4.0/internal/output/opentelemetry/exporter.go), vendored `otlpmetrichttp/doc.go`) [src]. With the default buckets, a p99 is coarse [inference]. TODO: send one run with the exponential setting to the Prometheus OTLP receiver, and check that `histogram_quantile(0.999, ...)` works.

## 5. Limits of one machine and distributed runs

### One machine

From [running-large-tests.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/testing-guides/running-large-tests.md) [doc]:

- One k6 process uses all CPU cores. With the tuning of the guide, one instance "can run 30,000-40,000 simultaneous users (VUs)", in some cases up to 300,000 HTTP requests per second.
- "Simple tests use ~1-5MB per VU (1000VUs = 1-5GB)". To estimate, run 100 VUs and multiply.
- Raise `ulimit -n` (the guide shows `250000`) and the local port range.
- Each VU has its own copy of a file that it uploads. Use `SharedArray` to share read-only data between VUs.
- `discardResponseBodies: true` saves memory. It does not apply to xk6-sse, which reads the stream itself [inference].

For the lab, a 1M-token prompt is about 4 MB (ADR 0012). Many VUs with long prompts each hold a copy of the request body [inference].

### k6-operator (TestRun CRD)

- `grafana/k6-operator` adds two CRDs: `TestRun` (one test, run once) and `PrivateLoadZone` (needs a Grafana Cloud account) ([README v1.7.0](https://github.com/grafana/k6-operator/blob/v1.7.0/README.md)) [src].
- `TestRun` (`k6.io/v1alpha1`) needs the script (a ConfigMap or a PersistentVolume) and `parallelism`, the number of runner pods. Other fields: `separate`, `arguments`, `runner`, `starter`, `initializer`, `cleanup`, `quiet` ([testruns CRD](https://github.com/grafana/k6-operator/blob/v1.7.0/config/crd/bases/k6.io_testruns.yaml), [running-distributed-tests.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/testing-guides/running-distributed-tests.md)) [src] [doc].
- Install with `bundle.yaml` or with `helm install k6-operator grafana/k6-operator` ([install-k6-operator.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/set-up/set-up-distributed-k6/install-k6-operator.md)) [doc]. An xk6 extension needs your own image in the `image` field of the runner ([extensions.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/set-up/set-up-distributed-k6/usage/extensions.md)) [doc]. Whether the operator runner uses automatic extension resolution is not checked [unverified].
- Each runner sends its own metrics. With remote write, set a different `K6_PROMETHEUS_RW_LABELS` value for each process ([prometheus-remote-write.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/results-output/real-time/prometheus-remote-write.md), "Add static labels") [doc].
- The operator runs in a cluster. ADR 0012 puts the load client on the laptop, so the operator does not fit the lab path [inference].

### Grafana Cloud k6 load zones

- `k6 cloud run` needs an API token and a stack: `k6 cloud login`, or `K6_CLOUD_TOKEN` and `K6_CLOUD_STACK_ID`. `k6 cloud load-zone list` shows the public zones (IDs such as `amazon:us:ashburn`) and the private zones ([cloud-commands.md](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/reference/cloud-commands.md)) [doc].
- In cloud tests, `preAllocatedVUs` and `maxVUs` count against the subscription ([arrival-rate-vu-allocation](https://github.com/grafana/k6-docs/blob/1888bdcac4cf5a238fdf32cf331270680b888e27/docs/sources/k6/next/using-k6/scenarios/concepts/arrival-rate-vu-allocation.md)) [doc].
- The script syntax that spreads the load over zones (`options.cloud.distribution` in older docs) is on grafana.com, which was blocked [unverified].
- Cloud load generators do not come from your IP. The NLB allows only your IP (`loadBalancerSourceRanges`), so a cloud run needs more source ranges [inference].

## 6. Official LLM examples

- The k6 OSS docs at `1888bdc` have no guide for LLM or OpenAI API load tests. A search for `openai`, `llm`, `chat/completions` and `text/event-stream` in the docs and in `grafana/k6/examples` found only an AI coding-assistant setup page [doc] [src].
- The nearest example is `llm.js` in the xk6-sse README, from the llama.cpp server bench. It is community code, not Grafana code [src].
- A Grafana blog post on this topic was not checked, because grafana.com was blocked [unverified].

## Gaps for the lab

- `vllm bench serve` reports no TTFO (ADR 0012). xk6-sse can find TTFO from `delta.content` [inference].
- xk6-sse opens a new connection for each request. To keep the TLS handshake out of TTFT, start the clock at the `open` event. Or keep the handshake in TTFT and compare with the network floor of the same run [inference].
