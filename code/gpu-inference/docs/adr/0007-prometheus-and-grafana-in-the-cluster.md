---
status: accepted
---

# Prometheus and Grafana in the cluster

The load tests must show TTFT and TTFO live on a Grafana dashboard. The cost must stay inside the $100 budget.

## Decision

- Flux installs `kube-prometheus-stack` (Prometheus and Grafana) on the system node in Phase 4, before the first rung.
- The system node changes from t4g.medium (4 GiB) to t4g.large (8 GiB). It now also holds Prometheus and Grafana.
- Prometheus scrapes the `/metrics` endpoint of each vLLM pod. Grafana shows the server TTFT (`vllm:time_to_first_token_seconds`), the queue and the KV cache use.
- The load client measures TTFT and TTFO and exposes them as Prometheus histograms while it runs. Grafana shows the client and server numbers side by side.
- You open Grafana with `kubectl port-forward`. Grafana gets no load balancer.

## Considered options

- **Amazon Managed Prometheus and Amazon Managed Grafana.** No pods on the node, but an extra charge and more IAM setup.
- **Grafana Cloud, free tier.** No pods for Grafana, but the metrics leave AWS, and the free tier has limits.

## Consequences

- The system node costs more each hour. The price of t4g.large is not checked.
- `vllm bench serve` reports TTFT but not TTFO. Phase 5 checks if a small load client must replace it for TTFO.
- The DCGM exporter for GPU use and GPU memory is optional. Phase 4 adds it only if the node has room.
