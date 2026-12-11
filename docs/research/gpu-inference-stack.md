# GPU inference stack on EKS: model, vLLM, AWS and long-context facts

Question: Which facts does the GPU inference latency ladder (`code/gpu-inference/`) need? The topics are Qwen3.8-27B-FP8, vLLM, LMCache, the L40S, EKS, SOCI, ACK, agentgateway and AWS prices. The last topic is how large providers serve long context.

Related: [s3-model-loading-runai-vs-mountpoint](s3-model-loading-runai-vs-mountpoint.md): compares the streamer with the Mountpoint for S3 CSI driver. The streamer stays weight path A.

Related: [aws-lab-cost-and-ecr-facts](aws-lab-cost-and-ecr-facts.md): the NAT rate for us-east-1 is now checked: $0.045 per hour and per GB.

Related: [aws-vpc-eks-lab-facts](aws-vpc-eks-lab-facts.md): adds the regional NAT gateway, the S3 gateway endpoint limits and managed ACK through EKS Capabilities. The NAT rate of this note is still not checked for us-east-1.

Related: [aws-edge-protection-nlb](aws-edge-protection-nlb.md): adds where WAF attaches, the WAF body limits and CloudFront VPC origins with an NLB.

Related: [llm-mcp-guardrails-upstream](llm-mcp-guardrails-upstream.md): the GIE body-based router moved to `llm-d/llm-d-inference-payload-processor`.

Related: [keda-llm-inference-autoscaling](keda-llm-inference-autoscaling.md): the EPP metrics, the EPP flow control and how KEDA scales the vLLM pods.

Related: [k6-llm-load-test](k6-llm-load-test.md): `vllm bench serve` gives TTFT only. k6 with the xk6-sse extension can time TTFT and TTFO on the stream. The note also has the vLLM v0.35.0 stream fields (`delta.reasoning`, `delta.content`).

Related: [vllm-prefix-cache-vs-anthropic-prompt-caching](vllm-prefix-cache-vs-anthropic-prompt-caching.md): compares the vLLM prefix cache with Anthropic prompt caching.

Related: [eks-gpu-ami-family](eks-gpu-ami-family.md): agrees with the AL2023 SOCI facts and the v20261112 pin. v20261204 still has toolkit 1.20.2-1, so the pin stands. Adds the Bottlerocket SOCI settings and the AMI family choice.
Related: [eks-ami-pin-bot](eks-ami-pin-bot.md): the toolkit 1.20.2 issue is one reason not to auto-merge an AMI pin PR. That note gives the bot options for the pin.
Related: [epp-pod-selection-and-prefix-affinity](epp-pod-selection-and-prefix-affinity.md): how the llm-d-router v1.1.0 EPP scores and picks a pod, the prefix scorer settings and the session-affinity plugins.

Research date: 2026-12-08.

Evidence tags: [doc] a page that was opened. [src] code or a repo file that was read. [paper] a paper abstract or text, read on `huggingface.co/papers/<arxiv-id>` because arxiv.org was blocked. [computed] arithmetic from the facts above it. [unverified] no primary source was opened.

Hosts that were blocked from the sandbox: www.nvidia.com, resources.nvidia.com, docs.nvidia.com, b0.p.awsstatic.com, pricing.us-east-1.amazonaws.com, bottlerocket.dev, recipes.vllm.ai, docs.lmcache.ai, docs.claude.com, www.anthropic.com, arxiv.org, aboutamazon.com, llm-d.ai, qwen.ai. The AWS pricing pages opened, but they load the price tables with JavaScript.

## Model: Qwen3.8-27B-FP8

Source: [config.json](https://huggingface.co/Qwen/Qwen3.8-27B-FP8/raw/main/config.json) and [model card](https://huggingface.co/Qwen/Qwen3.8-27B-FP8) [doc].

- 64 layers in a repeat of 3 Gated DeltaNet (linear attention) layers and 1 full-attention layer: 16 full-attention layers.
- 24 query heads, 4 KV heads, head dim 256, hidden size 5120.
- Native context 262,144. The card says "extensible up to 1,000,000 tokens" with YaRN. The vLLM command uses `--hf-overrides` with `rope_type: yarn`, `factor: 4.0`, `--max-model-len 1000000` and `VLLM_ALLOW_LONG_MAX_MODEL_LEN=1`. Factor 2.0 gives about 524,288 tokens.
- FP8 format: e4m3, block size 128 × 128, dynamic activation scales. Embeddings, `lm_head`, norms and the vision blocks stay BF16.
- Size: 30.9 GB (28.77 GiB) for all files. Parameters: 24.70 B in FP8 plus 3.08 B in BF16 ([HF API](https://huggingface.co/api/models/Qwen/Qwen3.8-27B-FP8?blobs=true)) [doc]. The checkpoint has a vision encoder. `--language-model-only` skips it.
- License: Apache-2.0 [doc].
- Thinking is on by default. `--default-chat-template-kwargs '{"enable_thinking": false}'` turns it off for the server [doc] [src].
- KV cache for each token: 2 × 16 × 4 × 256 × bytes = 64 KiB at BF16, 32 KiB at FP8. 1M tokens: 61.0 GiB at BF16, 30.5 GiB at FP8 [computed].
- The 48 Gated DeltaNet layers keep a fixed state of 146.8 MiB for each sequence, at any length [computed from the config and `vllm/model_executor/layers/mamba/mamba_utils.py`, src].
- The smallest model of the family is Qwen3.5-0.8B: 873 M parameters, 1.77 GB at BF16, Apache-2.0 ([config](https://huggingface.co/Qwen/Qwen3.5-0.8B/raw/main/config.json)) [doc].

## vLLM

Current release: v0.35.0, 2026-12-08 ([releases](https://api.github.com/repos/vllm-project/vllm/releases)) [doc]. The [recipe](https://github.com/vllm-project/recipes/blob/main/models/Qwen/Qwen3.8-27B.yaml) gives `min_vllm_version: "0.17.0"` [doc].

| Fact | Source |
|---|---|
| Tool calls: `--enable-auto-tool-choice --tool-call-parser qwen3_coder`. Reasoning: `--reasoning-parser qwen3`. | recipe [doc] |
| The recipe does not list L40S (Ada) as tested hardware for the FP8 variant. vLLM accepts FP8 from compute capability 7.5. | recipe [doc], `quantization/fp8.py` [src] |
| Prefix caching is on by default and works for hybrid models. `--mamba-cache-mode` was removed in v0.35.0. | [PR #63830](https://github.com/vllm-project/vllm/pull/63830) [doc], `config/cache.py` [src] |
| A prefix hit can start only at a block edge. vLLM logs `Setting attention block size to N tokens`. N = 784 with BF16 KV. With FP8 KV the same rule gives 1,568. `--prefix-match-unit 64 --enable-mamba-shared-prefix-checkpoint` allows hits inside a block. | `platforms/interface.py` [src], [prefix caching doc](https://github.com/vllm-project/vllm/blob/v0.35.0/docs/features/automatic_prefix_caching.md) [doc], 1,568 [computed] |
| FP8 KV cache: `--kv-cache-dtype fp8`. On sm89 (L40S), FlashAttention does not accept FP8 KV, so vLLM uses FlashInfer. | [quantized KV doc](https://github.com/vllm-project/vllm/blob/v0.35.0/docs/features/quantization/quantized_kvcache.md) [doc], `attention/backends/fa_utils.py` [src] |
| Chunked prefill is on by default. `--max-num-batched-tokens` default is 2048 on a GPU with less than 70 GiB (L40S). | `engine/arg_utils.py` [src] |
| `--gpu-memory-utilization` default is 1.0 with the extensible KV cache. Set it in each pod when two pods share a GPU. | `config/cache.py` [src] |
| Load from S3: `vllm serve s3://<bucket>/<path> --load-format runai_streamer`, tuned by `--model-loader-extra-config '{"concurrency":N,"memory_limit":B}'`. The default buffer limit is 40 GB, so the buffers can take about the model size in host RAM. On a 32 GiB host, set `memory_limit`. | [streamer doc](https://github.com/vllm-project/vllm/blob/v0.35.0/docs/models/extensions/runai_model_streamer.md) [doc], [env vars](https://github.com/run-ai/runai-model-streamer/blob/master/docs/src/env-vars.md) [doc] |
| The streamer reads AWS credentials from the AWS SDK default chain. EKS Pod Identity credentials are not named in its docs. | [usage](https://github.com/run-ai/runai-model-streamer/blob/master/docs/src/usage.md) [doc], Pod Identity [unverified] |
| Native CPU offload: `--kv-offloading-size <GiB>` with `--kv-offloading-backend native` (`OffloadingConnector`) or `lmcache`. | `config/cache.py` [src], [offload doc](https://github.com/vllm-project/vllm/blob/v0.35.0/docs/features/kv_offloading_usage.md) [doc] |
| Metrics: `vllm:prefix_cache_queries`, `vllm:prefix_cache_hits`, `vllm:external_prefix_cache_hits`, `vllm:time_to_first_token_seconds`, `vllm:kv_cache_usage_perc`. A `_total` suffix on `/metrics` is not checked. | `v1/metrics/loggers.py` [src] |
| Benchmark: `vllm bench serve --dataset-name prefix_repetition` (prefix length, suffix length, number of prefixes) or `random --random-prefix-len`. `--percentile-metrics ttft` and `--metric-percentiles 50,95`. | `benchmarks/serve.py`, `benchmarks/datasets/datasets.py` [src] |

## LMCache

- Latest stable: v0.5.9, 2026-12-02. vLLM v0.35.0 pins `lmcache == 0.5.7.post1` ([releases](https://api.github.com/repos/LMCache/LMCache/releases)) [doc] [src].
- For hybrid Qwen models, use `--kv-transfer-config '{"kv_connector":"LMCacheMPConnector","kv_role":"kv_both"}'` and a separate process `lmcache server --chunk-size 784 --l1-size-gb <GiB>`. `--l1-size-gb` sets the CPU offload size ([recipe](https://github.com/LMCache/LMCache/blob/v0.5.9/docs/source/recipes/qwen3_5.rst)) [doc].
- The recipe still prints `--mamba-cache-mode align`. vLLM v0.35.0 rejects that flag. `--separate-object-groups` is an LMCache server flag, on by default [doc] [src].
- LMCache tested Qwen3.8-27B on 1 GPU, text only. Hybrid Qwen with tensor parallel is not in the tested list [unverified].

## NVIDIA L40S and AWS instances

- L40S on g6e: 48 GB per GPU ([g6e page](https://aws.amazon.com/ec2/instance-types/g6e/)) [doc]. g6e.xlarge: 1 GPU, 4 vCPU, 32 GiB. g6e.2xlarge: 1 GPU, 8 vCPU, 64 GiB. g6e.12xlarge: 4 GPU, 48 vCPU, 384 GiB [doc].
- L40S datasheet values: 864 GB/s, FP8 733 TFLOPS dense, BF16 362 TFLOPS dense, PCIe Gen4 x16, no NVLink [unverified]. Check at resources.nvidia.com.

## AWS prices (us-east-1)

| Item | Price | Tag |
|---|---|---|
| EKS control plane | $0.10/h (extended support $0.60/h) | [doc](https://aws.amazon.com/eks/pricing/) |
| NLB | $0.0225/h + $0.006 per NLCU-hour | [doc](https://aws.amazon.com/elasticloadbalancing/pricing/) |
| NAT gateway | $0.045/h + $0.045/GB. The page shows this for US East (Ohio). | [doc](https://aws.amazon.com/vpc/pricing/), us-east-1 [unverified] |
| Public IPv4 | $0.005/h | [doc](https://aws.amazon.com/vpc/pricing/) |
| Interface endpoint | $0.01/GB processed. About $0.01/h for each AZ. | [doc](https://aws.amazon.com/privatelink/pricing/), hourly [unverified] |
| AWS WAF | $5 per web ACL-month, $1 per rule-month, $0.60 per million requests, to 2027-01-31 | [doc](https://aws.amazon.com/waf/pricing/) |
| ECR storage | $0.10/GB-month, no charge for transfer in the same region | [doc](https://aws.amazon.com/ecr/pricing/) |
| g6e.xlarge / g6e.2xlarge / g6e.12xlarge | ~$1.861 / ~$2.242 / ~$10.493 per hour on-demand | [unverified] |
| t4g.medium | ~$0.0336/h | [unverified] |
| S3 Standard | ~$0.023/GB-month | [unverified] |
| Spot | No static AWS page. Use `aws ec2 describe-spot-price-history`. | [doc](https://aws.amazon.com/ec2/spot/pricing/) |

## EKS, image volumes and SOCI

- Latest EKS version: 1.37 ([versions](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html)) [doc].
- The `image` volume is stable and on by default since Kubernetes v1.36. It mounts read-only ([volume types](https://kubernetes.io/docs/reference/storage/volume-types/#image)) [doc]. containerd supports it from v2.1 [doc].
- EKS AL2023 NVIDIA AMI v20261119 has containerd 2.3.7. Its nvidia-container-toolkit 1.20.2 can break GPU pods with `hostUsers: false`, and AWS says to pin GPU nodes to v20261112 ([release](https://github.com/awslabs/amazon-eks-ami/releases/tag/v20261119)) [src].
- Every AL2023 AMI, NVIDIA included, installs soci-snapshotter. Turn on parallel pull with `featureGates.FastImagePull: true` in the NodeConfig user data ([EKS guide](https://docs.aws.amazon.com/eks/latest/userguide/ml-inference-gpu-nodepool-cli.html)) [doc]. nodeadm ignores the gate below 4 vCPU or 7 GiB ([config.go](https://github.com/awslabs/amazon-eks-ami/blob/v20261119/nodeadm/internal/containerd/config.go)) [src]. The nodeadm examples recommend an EBS root volume of at least 600 MiB/s [src].
- Parallel pull needs no SOCI index. Only lazy loading needs one (SOCI Index Manifest v2, made with `soci convert`) ([parallel mode](https://github.com/awslabs/soci-snapshotter/blob/v0.16.1/docs/parallel-mode.md)) [src]. soci-snapshotter v0.16.1 is current [src].
- No source shows SOCI parallel pull for an image volume [unverified].

## ACK for Karpenter

- The Karpenter v1.15 getting-started CloudFormation creates a node role, 6 controller policies, an SQS queue with its policy and 5 EventBridge rules. It creates no instance profile ([cloudformation.yaml](https://github.com/aws/karpenter-provider-aws/blob/main/website/content/en/v1.15/getting-started/getting-started-with-karpenter/cloudformation.yaml)) [src].
- ACK has a CRD for each: `iam` Role, Policy and ServiceLinkedRole, `sqs` Queue, `eventbridge` Rule, `eks` PodIdentityAssociation and AccessEntry (`helm/crds` of the aws-controllers-k8s iam, sqs, eventbridge and eks controllers) [src].
- Gaps: ACK cannot create the IAM roles of its own controllers. The recommended policy of the IAM controller has no `iam:CreateServiceLinkedRole`, which the Spot service-linked role needs ([policy](https://github.com/aws-controllers-k8s/iam-controller/blob/v1.13.0/config/iam/recommended-inline-policy)) [src]. The node role needs an EKS access entry, which the CloudFormation stack does not create [src].

## Gateway API Inference Extension and agentgateway

- GIE v1.6.2 serves `InferencePool` at `inference.networking.k8s.io/v1`. The full endpoint picker moved to `llm-d/llm-d-router` ([README](https://github.com/kubernetes-sigs/gateway-api-inference-extension/blob/v1.6.2/README.md)) [src].
- The llm-d-router endpoint picker has a `prefix-cache-scorer` plugin that scores 0.0 to 1.0 from the cached-prefix match ratio ([README](https://github.com/llm-d/llm-d-router/blob/main/pkg/epp/framework/plugins/scheduling/scorer/prefix/README.md)) [src].
- agentgateway v1.8.1 (2026-12-01) translates an InferencePool v1 with `endpointPickerRef` ([testdata](https://github.com/agentgateway/agentgateway/blob/v1.8.1/controller/pkg/agentgateway/translator/testdata/backends/inferencepool.yaml)) [src]. agentgateway does no prefix scoring itself.
- AWS Load Balancer Controller latest release: v3.7.1, 2026-12-01 [src].

## Prompt caching at Anthropic

Source: [prompt caching docs](https://platform.claude.com/docs/en/build-with-claude/prompt-caching) [doc].

- Default lifetime 5 minutes, refreshed at no cost on each hit. Optional 1 hour with `"ttl": "1h"`.
- "You generally see improved time-to-first-token for long documents." The docs give no percentage. The "latency by up to 85%" claim is on www.anthropic.com [unverified].
- The cached prefix is `tools`, then `system`, then `messages`, up to the block with `cache_control`. A hit needs "100 percent identical prompt segments".
- The 1M-token window is the default on Opus 4.6 and later, Sonnet 4.6 and later, and Haiku 5.5 ([context windows](https://platform.claude.com/docs/en/build-with-claude/context-windows)) [doc]. No TTFT number is published.
- On an AWS page, Anthropic's Head of Compute says: "almost a million Trainium2 chips training and serving Claude today" ([Trainium customers](https://aws.amazon.com/ai/machine-learning/trainium/customers/)) [doc]. An AWS roundup titled "Project Rainier online" is dated 2025-11-03 [doc].

## Long-context methods

| Method | Claim | Source |
|---|---|---|
| Uncached 1M prefill | "takes 30 minutes for an 8B LLM to process a prompt of 1M tokens on a single [A100] GPU" | [MInference](https://huggingface.co/papers/2407.02490) [paper] |
| MInference (sparse prefill) | up to 10× lower prefill latency | same [paper] |
| Mooncake (KV-cache-centric, disaggregated) | up to 525% more throughput in simulation. Kimi serves 75% more requests. | [2407.00079](https://huggingface.co/papers/2407.00079) [paper] |
| LMCache (CPU offload) | 1.9–8.1× smaller TTFT | [2510.09665](https://huggingface.co/papers/2510.09665) [paper] |
| llm-d | prefix-cache-aware routing gives "2x faster TTFT" than round-robin. Also a tiered prefix cache and P/D disaggregation. | [llm-d](https://github.com/llm-d/llm-d) [doc] |
| NVIDIA Dynamo | separate prefill and decode GPU pools, and a KV-aware router. Its KV Block Manager is deprecated since v1.5.0 and removed in v1.8.0. | [dynamo](https://github.com/ai-dynamo/dynamo) [doc] |
| DistServe (P/D disaggregation) | 7.4× more requests or 12.6× tighter SLO | [2401.09670](https://huggingface.co/papers/2401.09670) [paper] |
| Ring Attention | context up to device count times longer | [2310.01889](https://huggingface.co/papers/2310.01889) [paper] |
| vLLM prefill context parallel | `--prefill-context-parallel-size` splits a long request across GPUs to control TTFT | [docs.vllm.ai](https://docs.vllm.ai/en/latest/serving/context_parallel_deployment/) [doc] |
| DeepSeek MLA | KV cache 93.3% smaller than DeepSeek 67B | [DeepSeek-V2](https://github.com/deepseek-ai/DeepSeek-V2) [doc] |
| DeepSeek sparse attention (V3.2) | attention cost O(L²) to O(Lk), k = 2048 | [2512.02556](https://huggingface.co/papers/2512.02556) [paper] |
| Hybrid 3:1 Gated DeltaNet | three Gated DeltaNet layers for each full-attention layer | [transformers qwen3_5](https://huggingface.co/docs/transformers/model_doc/qwen3_5) [doc] |

## Open items

- The L40S datasheet values, the g6e and t4g prices and the us-east-1 NAT rate need a check from the host.
- These items need a test in the lab:
  - FP8 on L40S for this model.
  - The 1,568-token block with FP8 KV.
  - Pod Identity credentials for the streamer.
  - SOCI with an image volume.
