---
status: accepted
---

# One 27B model on L40S for every rung

The ladder must show what each optimization buys in milliseconds. A small model makes each gain small, and two models make the rows hard to compare.

## Decision

- Every rung uses Qwen3.8-27B-FP8 with vLLM.
- Rungs 1–8 run on g6e.xlarge (1 × L40S, 48 GB). The routing rung uses 2 × g6e.xlarge.
- The 1M-context row runs once on g6e.12xlarge (4 × L40S, tensor parallel 4).
- The OpenCode demo uses the same model.
- The budget cap is $100, with alerts at $50 and $80.

## Considered options

- **Qwen3.5-9B on L4 (g6.xlarge) for the ladder, 27B for the demo only.** Cheaper, and 1M fits on one L40S. But the gains are about 3 times smaller in ms, and the demo model is not the measured model.
- **Qwen2.5-7B-Instruct-1M.** Upstream vLLM removed its dual chunk attention, so its 1M mode is gone.
- **DeepSeek models.** The current ones do not fit on one GPU. The small R1 distills write thinking tokens first and are weak at tool calls.

## Consequences

- No rung runs on the L4. The cheapest GPU node is g6e.xlarge.
- One L40S holds about 450k tokens of KV cache for this model. 1M needs 4 GPUs.
- The G and VT vCPU quota must be at least 52. If AWS grants less, the 1M row uses Qwen3.5-9B on one L40S.
