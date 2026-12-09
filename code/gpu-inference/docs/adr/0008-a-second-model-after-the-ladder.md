---
status: accepted
---

# A second model after the ladder

The lab must show that one OpenAI-compatible URL can serve more than one model, and that each model scales on its own GPUs. ADR 0001 keeps one model for all rungs, so the ladder stays comparable.

## Decision

- A new Phase 12 comes after the write-up. It is not a rung, and it does not change the ladder.
- The second model is Qwen3.5-9B on one L4 (g6.xlarge), in its own InferencePool. ADR 0001 names this model and GPU as the cheap option.
- A client selects the model with the `model` field of the OpenAI request. agentgateway sends the request to the pool of that model.
- Each pool scales on its own: an autoscaler adds vLLM pods when requests wait, and Karpenter adds the GPU node of the right type.

## Considered options

- **LoRA adapters on the 27B model.** No extra GPU, but it shows one model with adapters, not two pools that scale on their own.
- **A design-doc section only.** No cost, but no proof.

## Consequences

- One g6.xlarge for a few hours adds cost. Its price is not checked.
- How agentgateway reads the `model` field is not checked. The body-based router of the Gateway API Inference Extension is the other option. Phase 12 checks both.
- The autoscaler (KEDA or the Kubernetes HPA with a Prometheus metric) is new. Phase 12 selects it.
