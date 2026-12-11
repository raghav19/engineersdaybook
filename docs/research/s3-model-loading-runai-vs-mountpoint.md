# Model weights from S3: the Run:ai streamer against the Mountpoint for S3 CSI driver

Question: Is the Mountpoint for Amazon S3 CSI driver a better way than the Run:ai Model Streamer for vLLM to load the weights from S3? Does Mountpoint read with concurrency? For weight path A of the GPU inference lab (`code/gpu-inference/docs/concepts.md`).
Source: [vLLM Run:ai Model Streamer](https://docs.vllm.ai/en/latest/models/extensions/runai_model_streamer.html), [EKS: Mountpoint for Amazon S3 CSI driver](https://docs.aws.amazon.com/eks/latest/userguide/s3-csi.html), Mountpoint [`CONFIGURATION.md`](https://github.com/awslabs/mountpoint-s3/blob/main/doc/CONFIGURATION.md) and [`SEMANTICS.md`](https://github.com/awslabs/mountpoint-s3/blob/main/doc/SEMANTICS.md) on `main`. Latest releases: `mountpoint-s3-1.26.0` and CSI driver `v2.10.0`. All read on 2026-12-11.
Related: [gpu-inference-stack](gpu-inference-stack.md): it has the streamer flags of vLLM v0.35.0 and the 40 GB default buffer. This note adds the Mountpoint comparison.

Evidence tags: [doc] a page that was opened. [inference] a conclusion from the facts above it. [unverified] no source checked it.

## The Run:ai streamer

- "Run:ai Model Streamer is a library to read tensors in concurrency, while streaming it to GPU memory." [doc] vLLM
- `vllm serve s3://<bucket>/<path> --load-format runai_streamer`. It reads into a CPU buffer, then streams to the GPU. [doc] vLLM
- `--model-loader-extra-config`: `concurrency` (for S3, the number of client instances), `memory_limit` (the CPU buffer in bytes), `distributed` (CUDA and ROCm only). [doc] vLLM
- It accepts a local path or an object store URI (S3, GCS, Azure). [doc] vLLM

## The Mountpoint for S3 CSI driver

- It shows an S3 bucket as a volume. Applications read the objects through a file system interface with no code change. [doc] EKS
- Static provisioning only: a PersistentVolume names an existing bucket in `volumeAttributes.bucketName`. No Fargate, no Windows, no Hybrid Nodes. Not all POSIX features. [doc] EKS
- Concurrency: Mountpoint uses range `GET` requests to read one sequential file in parallel. It serves up to 16 concurrent file operations by default (`--max-threads`). The part size is 8 MiB by default (`--read-part-size`). The throughput target is the network bandwidth of the instance (`--maximum-throughput-gbps`). [doc] `CONFIGURATION.md`
- It prefetches ahead of the reads, up to 2 GiB for each file handle by default. `--memory-target` (at least 512 MiB) limits its buffers. [doc] `CONFIGURATION.md`
- A local cache (`--cache <dir>`) and a shared cache in an S3 Express One Zone bucket (`--cache-xz`) are optional. [doc] `CONFIGURATION.md`
- It is "optimized for reading large files sequentially". It also supports random reads. [doc] `SEMANTICS.md`

## Comparison for the lab

| | Run:ai streamer | Mountpoint CSI driver |
|---|---|---|
| Purpose | Loads a model into GPU memory | A general file system on S3 |
| Concurrency | Across the tensors, set by `concurrency` | Parallel range GETs inside each file, up to 16 operations |
| Parts in the cluster | None. The pod needs an S3 role | The driver add-on, its role, and a PV and PVC for each bucket |
| Cache between pods | None | Optional local or S3 Express cache |

- Decision of the owner (2026-12-11): the streamer stays weight path A. Mountpoint adds parts and is not a model loader. [inference]
- The streamer also accepts a local path, so the two can run together: the streamer reads files from a Mountpoint mount. [inference]
- Not measured: how fast the vLLM default loader reads safetensors through Mountpoint, and whether the local cache helps a second pod on the same node. A third weight path in the cold-start phase can measure both. [unverified]
