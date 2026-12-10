---
status: accepted
---

# KEDA scales the vLLM pods from zero on the endpoint picker queue

Each model pool must scale on its own ([ADR 0008](0008-a-second-model-after-the-ladder.md)). A GPU node must run only while a model needs it. The owner wants each pool to scale to zero.

## Decision

- KEDA v2.21.1 changes `replicas` of the vLLM Deployment of each InferencePool. Karpenter adds and removes the GPU nodes ([ADR 0002](0002-karpenter-is-the-only-node-autoscaler.md) stays). The two never call each other.
- The signal is the queue of the endpoint picker (EPP), `llm_d_epp_flow_control_queue_size`, through Prometheus. It exists at 0 pods. The EPP needs the `flowControl` feature gate.
- `minReplicaCount: 0`. KEDA does 0 → 1 itself. For 1 → N, KEDA makes an HPA, and the HPA decides.
- KEDA starts on Day 3, on the pool of the small test model. During rungs 1 to 8 (Day 4), the 27B pool has a fixed pod count in Git and no `ScaledObject`. Rung 7 needs exactly 2 pods. On Day 5, each model pool gets a `ScaledObject`.
- A vLLM Deployment that a `ScaledObject` owns has no `spec.replicas` in Git. Otherwise Flux sets it back.
- Each hop waits longer than the bring-up: the client, the NLB idle timeout, the Envoy route timeouts and the EPP request TTL ([the network doc](../network.md#a-request-while-the-pool-is-at-zero)).
- `maxReplicaCount` fits the 52 vCPU quota and the $100 budget.

## Considered options

- **KEDA on the vLLM queue `vllm:num_requests_waiting`, with a minimum of 1.** No flow control is needed, but the metric does not exist at 0 pods. So one GPU node runs all the time.
- **The Kubernetes HPA with a Prometheus adapter.** It cannot scale to 0.
- **No autoscaler.** Simple, but it does not show that each pool scales on its own.

## Consequences

- The first request after an idle period waits for the full bring-up, which takes minutes. Its TTFT is the **cold TTFT**. The write-up shows it apart from the ladder.
- Not verified: the EPP image of Envoy AI Gateway v1.3.0 has the `flowControl` gate, and the EPP holds requests at 0 pods through Envoy AI Gateway. The llm-d guide names agentgateway, Istio and GKE only. Day 4 checks this before the EPP config is written. If it fails, the owner decides again.
- Not verified: the timeout of the Envoy call to the EPP while the EPP holds a request.
- KEDA `cooldownPeriod` controls only the scale to 0. The HPA `behavior` controls N → 1. Set both longer than the longest request.
- A scale-down removes a pod and its KV cache.
- KEDA runs on the system node. Its memory there is not checked.
- The facts and sources are in [`keda-llm-inference-autoscaling.md`](../../../../docs/research/keda-llm-inference-autoscaling.md).
