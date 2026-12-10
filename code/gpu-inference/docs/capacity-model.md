# Capacity model: from one pod to 1M users

Status: worksheet. The lab fills in the blanks, one test at a time.

## The idea

- The lab cannot serve 1M users. It can measure what one pod serves, and how well 2 pods add up.
- Users do not load a GPU. Active sessions and their turns do. So the model turns users into active sessions, and sessions into turns each second.
- One pod has two limits: the sessions that its KV cache holds, and the turns each second that it serves before TTFT p95 breaks. The smaller limit decides the number of pods.
- Scale-out takes minutes, and a burst takes seconds. So warm pods absorb a burst, and the model gives the warm headroom.
- Your laptop can push the lab to its limits. One k6 process runs 30,000 to 40,000 virtual users ([`k6-llm-load-test.md`](../../../docs/research/k6-llm-load-test.md)), and the lab reaches its limit at a few tens of sessions.

## The cast

Your inputs (assumptions, not measured):

| Name | Meaning |
|---|---|
| `U` | Users. The goals are 1,000,000 and 10,000,000. |
| `a` | Share of users with an open session at the peak hour. |
| `t_turn` | Time from one turn to the next turn of one session: the answer, then the user reads and types. |
| `T_slo` | Your TTFT p95 target for the user, after the network share and the buffer. |
| `b` | Buffer: more time on top of the measured TTFT. It covers what the lab does not see, for example a busy region. |
| Session shape | The shared prefix (system prompt and tools), the private tokens of each session, the new tokens of each turn, the thinking tokens of each answer. |

Measured in the lab, for one pod:

| Name | Meaning |
|---|---|
| `C` | Sessions that one pod serves with TTFT p95 under `T_slo`. Concurrent test. |
| `R` | Turns each second that one pod serves with TTFT p95 under `T_slo`. Gradual test. |
| `h` | Prefix-cache hit rate. vLLM metrics. |
| `k` | Scale-out efficiency: what 2 pods serve, divided by 2 × what one pod serves. Gradual test on 1 pod, then on 2 pods. |
| `T_up` | Time from a burst to the first token of a new pod. Burst test. |

## The flow in phases

### The tests on your laptop

```mermaid
sequenceDiagram
  participant K as k6 on your laptop
  participant E as NLB and Envoy
  participant V as vLLM pods
  participant P as Prometheus
  K->>E: load in one of three shapes
  E->>V: requests
  V-->>P: TTFT histogram, KV cache use, queue
  K-->>P: end-to-end times
```

k6 makes the load. vLLM measures the TTFT at the server (`vllm:time_to_first_token_seconds`, [`gpu-inference-stack.md`](../../../docs/research/gpu-inference-stack.md)). Each run also records the network floor (ADR 0012). Read p50, p90, p95 and p99 for each step.

The three shapes:

| Test | What it gives |
|---|---|
| Concurrent: 1, 2, 4 … 32 sessions, each with the session shape and a pause of `t_turn` | `C`, and `h` |
| Gradual: the arrival rate goes up in steps, a few minutes each | `R`, then `k` with 2 pods |
| Burst: a low rate, then 10 × the rate in a few seconds | `T_up`, the queue, the p99 during the burst |

All tests run with thinking on, as users do. Thinking tokens are decode work on the GPU, so they lower `R`. They also add to TTFO, and their count changes from turn to turn. So use the same prompt set in each run, and record the thinking tokens of each turn.

A p99 needs about 1,000 requests in each step, so that about 10 requests are above it. A p99.9 needs about 10,000.

### Which day fills which blank

Day 5 runs all the tests, after the rungs of Day 4:

- One pod: `C` and `R`.
- 2 pods with prefix-aware routing: `k` and `h`.
- KEDA scales from zero: `T_up`.

## The math

### 1. Users to load

- Active sessions: `A = U × a`.
- Turns each second (Little's law): `λ = A ÷ t_turn`.

### 2. Load to pods

- Pods for the sessions: `A ÷ C`.
- Pods for the turns: `λ ÷ R`.
- Pods: `N = max(A ÷ C, λ ÷ R) ÷ k`.
- GPUs: `N` × the GPUs of one pod (1 for g6e.xlarge).

### 3. Burst headroom

- A burst adds `Δλ` turns each second. New pods come only after `T_up`.
- Warm spare pods: `Δλ ÷ R`. They must hold for `T_up`. After that, KEDA and Karpenter add pods.

### 4. Cost

- Cost each hour: `N` × the price of one node for each hour.

### 5. TTFT for the user

- Add random samples of the server TTFT (the vLLM histogram) and of the network share (the floor probes). Percentiles do not add, so add the samples, then read p50, p90, p95 and p99 of the sums.
- Add `b` to each percentile. The result must be under `T_slo`. If it is not, lower the load for each pod: `C` and `R` get smaller, and `N` gets larger.

## Worked example with estimates

This example uses estimates from [the concepts doc](concepts.md) and [the plan](plan.md), not lab numbers. It shows how the math works. The lab replaces each estimate.

Your inputs, for the example only: `U` = 1,000,000 and 10,000,000. `a` = 10 %. `t_turn` = 30 s. Session shape: an 8k shared prefix and 12k private tokens.

| Step | 1M users | 10M users |
|---|---|---|
| Active sessions `A` = `U` × 0.1 | 100,000 | 1,000,000 |
| Turns each second `λ` = `A` ÷ 30 s | ≈ 3,300 | ≈ 33,000 |
| `C` from KV room: (8k + `C` × 12k) ≤ 390k | ≈ 31 | ≈ 31 |
| `R` from prefill: 0.8 ÷ 0.17 s | ≈ 4.7 | ≈ 4.7 |
| Pods for the sessions `A` ÷ `C` | ≈ 3,200 | ≈ 32,000 |
| Pods for the turns `λ` ÷ `R` | ≈ 700 | ≈ 7,000 |
| Pods, with `k` = 1 | ≈ 3,200 L40S | ≈ 32,000 L40S |
| Cost each hour, $1.861 for each node (rate not checked) | ≈ $6,000 | ≈ $60,000 |

One L40S holds about 390k tokens of KV cache. A cached turn needs about 0.17 s of prefill, and the example uses the GPU at 80 %.

In this example the KV room decides, not the compute. The math is linear, so 10 × the users needs 10 × the pods, if `k` stays 1. At 10M users, one region can have too few GPUs. Then the pods go in more regions, and each region adds its own network share. The estimate of `R` ignores the decode of the answers and of the thinking tokens, which also uses the GPU. So the real `R` is lower. Only the lab gives the real `C` and `R`.

## Why the model looks like this

- **Active sessions, not users**: a user who reads an answer holds KV cache but sends no turn.
- **Two limits for each pod**: a long session fills the KV cache before it fills the compute. Many short turns fill the compute first.
- **`k` from a real 2-pod test**: prefix-aware routing must keep the hit rate when the pods add up. If it does not, `k` is under 1.
- **Warm headroom, not only autoscaling**: a new GPU node, the image and 30.9 GB of weights take minutes.
- **No regional load**: the lab measures the limits of a pod. The network round trip of each region adds to TTFT, and the floor of each run shows it.

## The names

- **Active session**: a session with its KV cache on a pod, from its first turn to its last.
- **Turn**: one request of a session and its streamed answer.
- **Open model**: k6 starts new requests at a set rate, also when old requests still run. The gradual and burst tests use it.
- **Closed model**: a fixed number of sessions, and each one waits for its answer. The concurrent test uses it.

## Where each part is in the repo

- The base costs of prefill and the KV room: [the concepts doc](concepts.md).
- The load path and the network floor: [ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md).
- KEDA and scale from zero: [ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md).
- The days and the prices: [the plan](plan.md).

## What comes next

Read [the plan](plan.md) for the day that runs each test.
