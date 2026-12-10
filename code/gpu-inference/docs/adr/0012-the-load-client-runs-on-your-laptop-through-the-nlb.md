---
status: accepted
---

# The load client runs on your laptop, through the NLB

The lab measures TTFT and TTFO for each rung. The owner wants the numbers that a user feels, on the same path as OpenCode.

## Decision

- The load client runs on your laptop. It calls the public URL: NLB, then Envoy AI Gateway, then vLLM. No bench Job runs in the cluster.
- All rungs use this path. So the NLB, Envoy Gateway, Envoy AI Gateway, the InferencePool and the API key come on Day 3, before rung 1. The WAF filter and the token limits also come on Day 3.
- The client keeps its connections open, so the TLS handshake is only in the first request.
- Each run first measures the **network floor**: the TTFT of a 1-token prompt with `max_tokens: 1`. The ladder shows the floor next to each row.
- The client pushes its TTFT and TTFO histograms to the Prometheus remote-write receiver through `kubectl port-forward`. The push is not on the measured path.
- Rung 8 sends the same cached request through two routes of the same Envoy: a plain `HTTPRoute` to the vLLM Service, and the `AIGatewayRoute` with its filters. The difference is the gateway overhead.

## Considered options

- **A bench Job in the cluster.** No internet round trip in the numbers, but it is not what a user feels, and its path is not the path of OpenCode.
- **Both, the Job for the ladder and one laptop run.** Two sets of numbers to explain.
- **`kubectl port-forward` to the gateway for the load.** The traffic goes through the EKS API, which adds latency and is not made for load.

## Consequences

- Each TTFT holds the internet round trip and its jitter. Compare rungs from the same network, and read the floor of each run.
- The upload of a long prompt is in TTFT. A 1M-token prompt is about 4 MB.
- The NLB runs from Day 3, so it costs each hour from Day 3.
- [ADR 0007](0007-prometheus-and-grafana-in-the-cluster.md) changes: Prometheus gets the client numbers by remote write, not by a scrape. Prometheus needs `spec.enableRemoteWriteReceiver: true`.
- `vllm bench serve` reports no TTFO. The load client must read the stream and find the first answer token after the thinking tokens. Day 3 selects or writes the client.
- The network path and its timeouts are in [the network doc](../network.md).
