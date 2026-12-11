# KEDA for vLLM pods behind an InferencePool: signals, scale to zero and traps

Question: How can KEDA scale the vLLM pods of the GPU inference lab (`code/gpu-inference/`)? Which metric can start a pod from zero replicas? What does KEDA change for Karpenter, Flux and the gateway?

Related: [gpu-inference-stack](gpu-inference-stack.md): GIE v1.6.2, the InferencePool and the llm-d-router endpoint picker (EPP). This note adds the EPP metrics and the flow control of the EPP.
Related: [epp-pod-selection-and-prefix-affinity](epp-pod-selection-and-prefix-affinity.md): checks the four [unverified] statements of the section "How the InferencePool joins the gateway, the EPP and vLLM". Five parts are true. "The EPP carries no request traffic" is wrong: Envoy streams the request and response bodies to the EPP. Envoy AI Gateway v1.3.0 ignores `failureMode` and always fails closed.

Research date: 2026-12-10.

Evidence tags: [src] a source file or a release on GitHub that was opened. [doc] a docs page that was opened. [search] a search result summary. The page itself was not opened. [unverified] no primary source was opened.

Hosts that were blocked from the sandbox: keda.sh. The KEDA docs were read from `kedacore/keda-docs` on GitHub. llm-d.ai was not opened.

## KEDA version

- The latest release is v2.21.1 (15 Nov). v2.21.0 is from 23 Sep ([releases](https://github.com/kedacore/keda/releases)) [src]. The page does not show the year. The dates are most probably 2026.

## How KEDA scales

From the v2.21 docs ([scaling-deployments](https://github.com/kedacore/keda-docs/blob/main/content/docs/2.21/concepts/scaling-deployments.md), [scaledobject-spec](https://github.com/kedacore/keda-docs/blob/main/content/docs/2.21/reference/scaledobject-spec.md)) [doc]:

- KEDA has two phases. **Activation** scales from 0 to 1 and back. **Scaling** goes from 1 to N. For 1 to N, KEDA makes an HPA from the `ScaledObject`, and the HPA controller makes the decisions.
- When `minReplicaCount` is 1 or more, the scaler is always active, and KEDA ignores the activation value.
- Defaults: `pollingInterval` 30 s, `cooldownPeriod` 300 s, `minReplicaCount` 0, `maxReplicaCount` 100, `initialCooldownPeriod` 0 s.
- `cooldownPeriod` applies only to the scale to 0. The HPA does the scale-down from N to 1.
- `idleReplicaCount` accepts only 0.
- `fallback` sets a replica count for when a scaler is in an error state.
- KEDA copies `advanced.horizontalPodAutoscalerConfig.behavior` into the `behavior` of the HPA.
- The annotation `autoscaling.keda.sh/paused-replicas` sets a fixed replica count and stops the scaling. `autoscaling.keda.sh/paused` stops the scaling at the current count.

## The Prometheus scaler

From the v2.21 docs ([prometheus](https://github.com/kedacore/keda-docs/blob/main/content/docs/2.21/scalers/prometheus.md)) [doc]:

- Fields: `serverAddress`, `query`, `threshold`, `activationThreshold` (default 0), `ignoreNullValues` (default `true`), `authModes` (`bearer`, `basic`, `tls`, `custom`).
- The query must return one element, a vector or a scalar.
- With `ignoreNullValues: true`, KEDA ignores an empty result. With `false`, the scaler returns an error when Prometheus loses the target.

## vLLM metrics for the queue

- `vllm:num_requests_running`, `vllm:num_requests_waiting`, `vllm:num_requests_waiting_by_reason` (label `reason`: `capacity` or `deferred`) and `vllm:kv_cache_usage_perc` ([loggers.py](https://github.com/vllm-project/vllm/blob/main/vllm/v1/metrics/loggers.py), `main` branch) [src].
- A pod at 0 replicas sends no metrics. These metrics cannot start the first pod. [inference]

## The llm-d KEDA path with EPP metrics

From the llm-d guide ([keda-epp README](https://github.com/llm-d/llm-d/blob/main/guides/workload-autoscaling/keda-epp/README.md)) [doc]:

- EPP metrics: `llm_d_epp_inflight_requests` (the default `inflight` signal), `llm_d_epp_flow_control_queue_size` (`queue`), `llm_d_epp_flow_control_pool_saturation` (`saturation`) and `llm_d_epp_request_running`.
- "Scale-to-zero requires a Flow Control signal (the `queue` or `saturation` path), not the default `inflight` signal." Set `minReplicaCount: 0` only after you test the scale-up from 1 replica.
- The example values: `minReplicaCount` 1, `maxReplicaCount` 8, queue threshold 1, `pollingInterval` 15 s, `cooldownPeriod` 300 s, scale-up and scale-down stabilization 300 s each.
- "New replicas take minutes to load a model, so scale-up can overshoot."
- The prefix-cache affinity filter can keep the traffic on the old replicas, so a new replica can stay idle.
- The guide names agentgateway, Istio and GKE as gateways. It does not name Envoy Gateway or Envoy AI Gateway.
- The guide names vLLM as the tested model server.

From search results only [search]:

- The flow control of the EPP is behind the feature gate `flowControl` in the `EndpointPickerConfig` ([flow-control.md](https://github.com/llm-d/llm-d/blob/main/docs/architecture/router/flow-control.md)). Without the gate, the EPP logs that it uses "legacy admission control".
- With flow control on and 0 ready pods, the EPP holds the requests in a queue. When a pod is ready, the EPP sends them ([README.hpa-epp](https://github.com/cncf/testing-llm-d/blob/main/guides/workload-autoscaling/README.hpa-epp.md)).
- The example `defaultRequestTTL` is `60s`. A request past its TTL gets `503 rejected-no-endpoints` when the pool is empty, and `429` when it has endpoints.
- For llm-d-router v0.11.0, `saturationDetector` is under `flowControl`, and the API group is `llm-d.ai` ([batch-gateway PR #308](https://github.com/opendatahub-io/batch-gateway/pull/308)).
- Open bug: concurrent requests with the same `x-request-id` can leak the in-flight count. The EPP then stops sending requests until a restart ([llm-d-router #3142](https://github.com/llm-d/llm-d-router/issues/3142)).
- The Workload Variant Autoscaler (WVA) of llm-d publishes `wva_desired_replicas` for KEDA or an HPA. It knows about pending pods and about more than one variant of a model. The `VariantAutoscaling` CRD is deprecated in llm-d 0.8.0 ([hpa-wva docs](https://llm-d.ai/docs/dev/architecture/advanced/autoscaling/hpa-wva)).
- Open bug: the WVA scale from zero on the KEDA backend sometimes fails, because the InferencePool is not yet in the datastore ([llm-d-autoscaling #1403](https://github.com/llm-d/llm-d-autoscaling/issues/1403)).

## KEDA HTTP add-on

- Status: "**Project status: beta**", with a v1.0 release planned ([README](https://github.com/kedacore/http-add-on)) [src].
- The README says that HTTP scaling can need integration "into the HTTP routing system in the cluster". The README does not describe the interceptor. That the interceptor is a proxy in the request path is [unverified].

## How the InferencePool joins the gateway, the EPP and vLLM

From the InferencePool v1 schema of GIE v1.6.2 in the Flux schema catalog [src]:

- `spec.selector.matchLabels` (required) selects the model server pods by label, in the same namespace only. A new KEDA replica with the label becomes a pool member. No config change is necessary.
- `spec.targetPorts` (required, 1 to 8) gives the pod ports. The EPP treats each `podIP:port` as one endpoint.
- `spec.endpointPickerRef` names the EPP: `name` (required), `kind` (default `Service`), `port.number` (required for a Service).
- `spec.endpointPickerRef.failureMode` is `FailOpen` or `FailClose`. The default is `FailClose`: when the EPP does not answer, the gateway does not send the request.
- `spec.appProtocol` is `http` (default) or `kubernetes.io/h2c`.

These statements come from the discussion of 2026-12-10. No source was opened for them [unverified]:

- The gateway asks the EPP over gRPC `ext_proc` which pod gets the request. The gateway then sends the request directly to the pod IP. The EPP carries no request traffic.
- The EPP scrapes `/metrics` of each pool member and keeps its prefix index in process memory. After an EPP restart, the prefix scores are 0 until new requests fill the index again. The load scorers still work.
- The default prefix scorer predicts the cache contents from the routing history of the EPP. A precise mode reads the KV cache events of vLLM.
- The usual EPP port is 9002.

## Not checked

- Which EPP image the Envoy AI Gateway v1.3.0 InferencePool example deploys, and whether it has the `flowControl` gate.
- The bring-up time of one Qwen3.8-27B-FP8 pod on a new g6e node. The lab measures it on Day 5.
- The memory of the KEDA operator and its metrics server on the t4g.large system node.
- The names of the prefix plugin settings (block size, LRU capacity for each server).
- Whether llm-d has a session-affinity scorer that reads a session header.
