# Handoff: KEDA in the GPU inference lab, research done, design not changed

Written on 2026-12-10. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branch, the PR and the docs on `main`.
Read first: `AGENTS.md`, then the project [`README.md`](../../README.md), [`CONTEXT.md`](../../CONTEXT.md) and [the design](../design.md).
Earlier handoff: [`gpu-inference-2026-12-09.md`](gpu-inference-2026-12-09.md). Its next steps (merge, owner steps, Day 1) still apply.

## Goal

The owner wants KEDA in the lab. KEDA must scale the vLLM pods of each model pool on a queue metric. Karpenter then adds or removes the GPU nodes. This session was a discussion and research only. No design doc, ADR or plan changed. Nothing ran on AWS.

## State of the work

- Branch `research/keda-llm-autoscaling`. The PR is in the `docs/handoff.md` entry of this document.
- Worktree: `../engineersdaybook.worktrees/keda-llm-autoscaling` next to the clone.
- The AWS cost is $0.
- Research notes (in `docs/research/`):
  - [`keda-llm-inference-autoscaling.md`](../../../../docs/research/keda-llm-inference-autoscaling.md): KEDA v2.21.1, the Prometheus scaler, the vLLM queue metrics, the EPP metrics and flow control, scale to zero, the InferencePool v1 fields.
  - [`vllm-prefix-cache-vs-anthropic-prompt-caching.md`](../../../../docs/research/vllm-prefix-cache-vs-anthropic-prompt-caching.md): the vLLM prefix cache compared with Anthropic prompt caching.
- The lab is at Day 1. The Day 1 build did not start. The branch `gpu-inference/p2-vpc` exists on the remote.

## What the discussion settled

These are explanations that the owner accepted. They are not owner decisions yet.

- Recommendation, not yet approved: KEDA starts to scale after the ladder. KEDA must not change the pod count during rungs 1 to 8 (ADRs 0001 and 0006). Rung 7 needs exactly 2 pods.
- KEDA does not replace Karpenter. ADR 0002 stays. KEDA changes `replicas` of the vLLM Deployment. A new pod is Pending, and Karpenter starts a node for it. The two never call each other.
- KEDA does 0 → 1 itself. For 1 → N, KEDA makes an HPA, and the HPA decides.
- vLLM is a Deployment, not a DaemonSet. The NVIDIA device plugin is the DaemonSet.
- A pod asks for `nvidia.com/gpu: 1` as a resource limit. One GPU goes to one pod. g6e.xlarge has 1 GPU, so one vLLM replica uses one node.
- The scale signal sets the range:
  - `vllm:num_requests_waiting` works for 1 → N only. At 0 pods the metric does not exist.
  - `llm_d_epp_flow_control_queue_size` works for 0 → 1 and 1 → N. The EPP holds the requests while no pod is ready. This needs the EPP `flowControl` feature gate.
- More pods give more GPU capacity and more KV cache memory in total. The queue does not give capacity. The utilization formula in [the concepts doc](../concepts.md) shows when one pod is not enough.
- The InferencePool selects the vLLM pods by a label that the owner chooses. The gateway asks the EPP which pod gets each request, then sends the request directly to that pod.
- The EPP keeps its prefix index in memory. After an EPP restart, routing still works on load, and each active chat can get one slow turn. A vLLM pod that stops loses its real cache.
- The vLLM prefix cache and Anthropic prompt caching use the same technique (the second research note).

## Decisions of the owner

| Topic | Choice |
|---|---|
| Pod autoscaler | KEDA. This closes the "KEDA or HPA" point of [ADR 0008](../adr/0008-a-second-model-after-the-ladder.md). Write it in an ADR. |

## Open questions for the owner

1. Does KEDA start after the ladder, as recommended?
2. Is scale to zero in scope? If yes, KEDA uses the EPP queue and the gateway needs flow control. If no, KEDA uses the vLLM queue for 1 → N only.
3. Day 6 is full (the 1M session, the write-up, the second model). Does KEDA get a Day 7, or does the 1M session move?

## Next steps

1. Merge the PR of this branch. → check: the PR is merged.
2. Continue with the next steps of the [handoff of 2026-12-09](gpu-inference-2026-12-09.md): the owner steps, then Day 1. → check: the checks of that handoff.
3. The owner answers the three open questions. → check: the answers are in an ADR.
4. Write ADR 0011 for KEDA. Update [ADR 0008](../adr/0008-a-second-model-after-the-ladder.md), the scale-out diagram of [the design](../design.md), the system node list and the day of KEDA in [the plan](../plan.md). → check: `rg -n "KEDA or" code/gpu-inference/docs` finds nothing.
5. Add two items to Day 3 of the plan. The first is a taint on the GPU NodePool and a toleration on vLLM. The second is a `startupProbe` on vLLM with a limit of minutes. → check: the plan has both.
6. On Day 4, do this before you write the EPP config. Find the EPP image of the Envoy AI Gateway v1.3.0 InferencePool example. Check that it has the `flowControl` gate. → check: the answer is in the research note.

## Not verified

- Which EPP image Envoy AI Gateway v1.3.0 deploys, and whether flow control works through Envoy AI Gateway. The llm-d guide names agentgateway, Istio and GKE only.
- The `flowControl` feature gate, the request TTL and the hold of requests at 0 pods come from search results only.
- The bring-up time of one 27B pod on a new node. The step table of the discussion was an estimate. Day 5 measures it.
- The memory of KEDA on the t4g.large system node.
- The EPP statements in the research note that have the tag [unverified].

## Traps

- The example EPP request TTL is 60 s. A 27B cold start takes minutes. Without a longer TTL, Envoy route timeout and client timeout, the first request after scale from zero fails with `503`.
- Remove `spec.replicas` from the vLLM Deployment in Git. If it stays, Flux sets it back each time KEDA changes it.
- KEDA `cooldownPeriod` (default 300 s) applies only to the scale to 0. The HPA `behavior` controls the scale-down from N to 1. Set both longer than the longest request.
- The prefix scorer can keep the traffic on the old pod, so a new pod can stay idle.
- A scale-down removes a pod and its KV cache. `controller.kubernetes.io/pod-deletion-cost` can protect the busiest pod.
- Set `maxReplicaCount` so that it fits the 52 vCPU quota and the $100 budget.
- Open bug llm-d-router #3142: requests with the same `x-request-id` can stop the EPP until a restart.

## Sandbox traps

- Run git with `GIT_CONFIG_GLOBAL=/dev/null`. The sandbox has no `gh`. Use the GitHub MCP tools.
- `keda.sh` and `llm-d.ai` are blocked. Read the KEDA docs from `kedacore/keda-docs` and the llm-d docs from `llm-d/llm-d` on GitHub.

## Suggested skills

- `domain-modeling`: for ADR 0011.
- `gitops-knowledge` and the `flux-schema-catalog` MCP tools: for the `ScaledObject` and the Flux order. Check that the catalog has `keda.sh/v1alpha1`.
- `pr`: for the PR.
- `asd-ste100`: required before you finish a change.
