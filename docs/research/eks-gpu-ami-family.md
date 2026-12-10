# EKS node AMI family for the GPU inference lab: Bottlerocket or AL2023

Question: Which AMI family must the GPU inference lab (`code/gpu-inference/`) use on EKS 1.37? The lab has a t4g.large system node and Karpenter GPU nodes (g6e.xlarge, g6e.12xlarge, g6.xlarge). The options are Bottlerocket and the EKS-optimized Amazon Linux 2023 (AL2023).

Related: [gpu-inference-stack](gpu-inference-stack.md): the AL2023 SOCI facts, the AL2023 v20261112 pin and the open item "SOCI with an image volume". This note adds Bottlerocket and the AMI v20261204.

Related: [karpenter-eks-design-rules](karpenter-eks-design-rules.md): the alias form `family@version` and the `@latest` warning. This note uses them and does not get them again.

Related: [eks-ami-pin-bot](eks-ami-pin-bot.md): how a bot opens a pull request for each new AMI release, and how Karpenter rolls the nodes after the merge.

Research date: 2026-12-10.

Evidence tags: [doc] a docs page that I opened. [src] a repo file, a changelog or a release page on GitHub that I opened. [issue] a GitHub issue that I opened or found with an issue search. [search] a search result summary. I did not open the page itself. [inference] a conclusion from the facts above it. [unverified] I opened no primary source for it.

The sandbox blocked these hosts: karpenter.sh and aws.amazon.com (the blogs). The sandbox also refused the Karpenter docs source on raw.githubusercontent.com. Thus the Karpenter facts come from the EKS user guide, the Karpenter releases on GitHub and the older note.

## Short answer

| Question | Bottlerocket | AL2023 |
|---|---|---|
| GPU AMI for g6e and g6 | `aws-k8s-1.37-nvidia`, x86_64 [doc] | AL2023 x86_64 NVIDIA [doc] |
| NVIDIA driver and container toolkit in the AMI | Yes [doc] | Yes [doc] |
| NVIDIA device plugin | In the AMI [doc] | Not in the AMI. You install it [doc] |
| Driver for L40S and L4 | R580 [doc] | R580: 580.178.04 in v20261112 [src] |
| SOCI parallel pull | From v1.44.0, TOML settings [src] | From v20250821, `FastImagePull: true` [src] |
| Published boot time | "shorter boot times", no number [doc] | No AWS number |
| Image pull, 9.35 GB vLLM image, one AWS sample | 23.2 s [src] | 39.6 s [src] |
| Arm64 system node | `BOTTLEROCKET_ARM_64` [doc] | `AL2023_ARM_64_STANDARD` [doc] |
| User data | TOML [src] | `NodeConfig` YAML (nodeadm) [doc] |
| Karpenter RAID0 on instance store | Supported [doc] | Supported [doc] |

## 1. NVIDIA GPU support

Source: [EKS-optimized accelerated AMIs](https://docs.aws.amazon.com/eks/latest/userguide/ml-eks-optimized-ami.html) [doc], unless the line names a different source.

- The AMI variants for GPU instances:
  - AL2023 x86_64 NVIDIA: g6, g6e and other G and P types. AL2023 ARM NVIDIA: only p6e-gb200, p6e-gb300 and g5g.
  - Bottlerocket x86_64 `aws-k8s-nvidia`: g6, g6e and other G and P types. Bottlerocket arm64 `aws-k8s-nvidia`: only g5g.
- The Bottlerocket variants are `aws-k8s-1.32-nvidia` to `aws-k8s-1.37-nvidia`. They support x86_64 and aarch64 ([README](https://github.com/bottlerocket-os/bottlerocket/blob/develop/README.md)) [src].
- Both NVIDIA AMIs contain the NVIDIA driver and the CUDA user mode driver. They also contain the NVIDIA container toolkit, fabric manager, persistenced, the IMEX driver and the NVLink Subnet Manager.
- AL2023: "The EKS-optimized AL2023 NVIDIA AMIs do not include the NVIDIA Kubernetes device plugin or the NVIDIA DRA driver, and these must be installed separately."
- Bottlerocket: the AMI also contains the NVIDIA Kubernetes device plugin and the MIG manager. With the NVIDIA GPU operator, "you must disable the operator installation of the driver, toolkit, and device plugin".
- Bottlerocket v1.63.0 added a setting that turns the built-in device plugin on or off ([CHANGELOG](https://github.com/bottlerocket-os/bottlerocket/blob/develop/CHANGELOG.md)) [src]. This note did not read the name of the setting.
- The EKS best practices say the same about the device plugin. On AL2023, "You must install and configure the device plugin separately, typically via a DaemonSet" ([AI/ML compute](https://docs.aws.amazon.com/eks/latest/best-practices/aiml-compute.html)) [doc].
- Driver versions:
  - AL2023: one AMI has two drivers. A node selects the driver at first boot. g7 needs R595. "all other supported GPUs (including `g7e`) require NVIDIA driver version 580." Thus L40S (g6e) and L4 (g6) use R580.
  - AL2023 driver patch versions ([releases](https://github.com/awslabs/amazon-eks-ami/releases)) [src]:

    | AL2023 release | Date | R580 driver | nvidia-container-toolkit | containerd |
    |---|---|---|---|---|
    | v20261112 | 14 Nov | 580.178.04 | 1.20.1-1 | 2.3.7 |
    | v20261119 | 19 Nov | 580.178.04 | 1.20.2-1 | 2.3.7 |
    | v20261204 | 09 Dec | 580.196.11 | 1.20.2-1 | 2.3.7 |

  - Bottlerocket: R580 for Kubernetes 1.34 to 1.36. The 1.37 variants also have R595, for g7. Bottlerocket v1.53.0 moved all NVIDIA variants to R580 [src]. This note did not read the Bottlerocket R580 patch version [unverified].
- The toolkit 1.20.2-1 issue: it can stop GPU pods with `hostUsers: false`. The release notes say "pin GPU nodes to" v20261112 until an AMI has the fixed toolkit [src]. v20261204 still has 1.20.2-1, and its notes do not name a fix [src]. Thus the v20261112 pin in `plan.md` stays necessary [inference].
- This note did not read the toolkit version of Bottlerocket [unverified].

## 2. SOCI parallel pull and lazy loading

- AWS: "SOCI parallel pull/unpack mode improves end-to-end image pull performance". It gets a layer in chunks over many connections and unpacks layers in parallel ([AI/ML performance](https://docs.aws.amazon.com/eks/latest/best-practices/aiml-performance.html)) [doc].
- Minimum versions: "Amazon Linux 2023 (AL2023) > v20250821" and "Bottlerocket > v1.44.0" ([Karpenter blueprint, aws-samples](https://github.com/aws-samples/karpenter-blueprints/blob/main/blueprints/soci-snapshotter/README.md)) [src]. Bottlerocket v1.44.0 (2025-08-04) added `soci-snapshotter` to the Kubernetes variants [src].
- AL2023 setting: `featureGates.FastImagePull: true` in the `NodeConfig` user data ([GPU NodePool guide](https://docs.aws.amazon.com/eks/latest/userguide/ml-inference-gpu-nodepool-cli.html)) [doc]. nodeadm ignores the gate below 4 vCPU or 7 GiB (from [gpu-inference-stack](gpu-inference-stack.md)).
- Bottlerocket setting (TOML user data) [src], from the blueprint:

  ```toml
  [settings.container-runtime]
  snapshotter = "soci"
  [settings.container-runtime-plugins.soci-snapshotter]
  pull-mode = "parallel-pull-unpack"
  [settings.container-runtime-plugins.soci-snapshotter.parallel-pull-unpack]
  max-concurrent-downloads-per-image = 20
  concurrent-download-chunk-size = "16mb"
  max-concurrent-unpacks-per-image = 12
  discard-unpacked-layers = true
  ```

- The defaults are not the same [src]:

  | Parameter | AL2023 default | Bottlerocket default |
  |---|---|---|
  | downloads for each image | 20 | 3 |
  | unpacks for each image | 12 | 1 |
  | download chunk size | 16mb | unlimited |
  | discard unpacked layers | true | false |

  Thus on Bottlerocket, set all four values [inference].
- Lazy loading needs a SOCI index. Parallel pull needs none (from [gpu-inference-stack](gpu-inference-stack.md)). Parallel pull mode makes no FUSE mounts [search]. The SOCI docs give lazy loading and parallel pull as two separate pull modes ([parallel mode](https://github.com/awslabs/soci-snapshotter/blob/main/docs/parallel-mode.md)) [src].
- In EKS Auto Mode, the default NodeClass selects Bottlerocket for GPU instances, with SOCI parallel pull already on (GPU NodePool guide) [doc].
- Image volume: the SOCI docs do not mention it, and an issue search of `awslabs/soci-snapshotter` for "image volume" found nothing [src] [issue]. Both families have the containerd that image volumes need: AL2023 containerd 2.3.7 [src], Bottlerocket 1.37 variants containerd 2.3 [src]. SOCI with an image volume stays a test for the lab [unverified].
- Open Bottlerocket issue [#4949](https://github.com/bottlerocket-os/bottlerocket/issues/4949): "SOCI snapshotter ignores settings.container-registry.mirrors" [issue]. The lab pulls from ECR with no mirror, so this issue does not apply [inference].

## 3. Boot time and image pull time

- AWS says that Bottlerocket has "shorter boot times" ([Bottlerocket AMIs](https://docs.aws.amazon.com/eks/latest/userguide/eks-optimized-ami-bottlerocket.html)) [doc]. AWS gives no number for either family.
- The Karpenter SOCI blueprint pulled a 9,354,342,327-byte vLLM image [src]:
  - containerd with no SOCI: 2m10.8s.
  - SOCI on AL2023: 39.6 s.
  - SOCI on Bottlerocket: 23.2 s.
  - The page does not name the instance type. It asks for more than 8000 Mbps of network and EBS bandwidth. The SOCI settings and disks are not the same for the two families. Thus this is not a clean comparison [inference].
- An AWS blog says that EKS Auto Mode (Bottlerocket) nodes are ready "in under 25 seconds on most instance types" [search]. The sandbox blocked the blog host.
- Users report AL2023 boot times of about 30 s to 100 s, for each AMI version and setup ([#1696](https://github.com/awslabs/amazon-eks-ami/issues/1696), [#1751](https://github.com/awslabs/amazon-eks-ami/issues/1751), [#2210](https://github.com/awslabs/amazon-eks-ami/issues/2210)) [search]. These are not AWS numbers.
- For the lab, the cold start has minutes of weights load (from [gpu-inference-stack](gpu-inference-stack.md)). A boot difference of some seconds is small in that total [inference]. Measure it on Day 5.

## 4. Karpenter `EC2NodeClass`

- Latest Karpenter release: v1.15.4, 07 Dec. v1.14.5 and v1.9.5 are the LTS releases of the same day ([releases](https://github.com/aws/karpenter-provider-aws/releases)) [src]. The page does not show the year.
- An alias has the form `family@version`. `@latest` is "not recommended for production environments" (from [karpenter-eks-design-rules](karpenter-eks-design-rules.md)).
- The AWS self-managed Karpenter example uses `amiSelectorTerms: - alias: al2023@latest` with no `amiFamily` field. "When Karpenter launches a GPU instance type, it automatically selects the AL2023_x86_64_NVIDIA accelerated variant" (GPU NodePool guide) [doc].
- To pin the lab version, write the release tag after `@`: `al2023@v20261112` [inference]. For Bottlerocket the form is `bottlerocket@<version>` [inference]. This note did not read the exact Bottlerocket version string [unverified].
- That Karpenter selects the Bottlerocket NVIDIA variant for a GPU type is [unverified]. The sandbox blocked the karpenter.sh page.
- The same AWS example sets `instanceStorePolicy: RAID0` and `FastImagePull: true` [doc]. It gives the NodePool the label `amiFamily: al2023`. "The `amiFamily: al2023` label on the node template is what the NVIDIA device plugin DaemonSet uses to select these nodes." [doc]
- The EKS best practices apply to Karpenter "with Bottlerocket or AL2023 EKS Optimized AMIs" (AI/ML performance) [doc]. Set `instanceStorePolicy` to RAID0. This puts the kubelet and containerd storage on the NVMe instance store.

## 5. Graviton system node

- Bottlerocket "supports Amazon EC2 instances with `x86_64` and `arm64` processors" [doc].
- The managed node group `amiType` values include `AL2023_ARM_64_STANDARD` and `BOTTLEROCKET_ARM_64` ([Nodegroup API](https://docs.aws.amazon.com/eks/latest/APIReference/API_Nodegroup.html)) [doc]. Both families work on a t4g.large [inference].
- The t4g.large has 2 vCPU, so AL2023 ignores `FastImagePull` on it [inference]. The system node pulls only small images, so this does not matter [inference].

## 6. Items that can block one family

- Instance store [doc] ([accelerated instance specs](https://docs.aws.amazon.com/ec2/latest/instancetypes/ac.html)):

  | Type | vCPU | Memory | Instance store | Network (base / burst) | EBS (base / burst) |
  |---|---|---|---|---|---|
  | g6e.xlarge | 4 | 32 GiB | 1 × 250 GB NVMe | 2.5 / 20 Gbps | 125 / 625 MB/s |
  | g6e.12xlarge | 48 | 384 GiB | 2 × 1900 GB NVMe | 100 Gbps | 2500 MB/s |
  | g6.xlarge | 4 | 16 GiB | 1 × 250 GB NVMe | 2.5 / 10 Gbps | 125 / 625 MB/s |

  The g6e.xlarge EBS baseline is 125 MB/s. A 31 GB model image plus the vLLM image on EBS fills slowly. Put the containerd and SOCI data on the NVMe with RAID0 on both families [inference].
- AL2023 with `instanceStorePolicy: RAID0` "binds `/var/lib/soci-snapshotter-grpc` to the NVMe RAID0 array by default" (Karpenter blueprint) [src].
- Bottlerocket with RAID0: Karpenter "automatically binds all directories (including SOCI's) to the NVMe array". The blueprint replaces RAID0 with `apiclient ephemeral-storage` bootstrap commands only to keep SOCI on EBS [src]. The lab wants SOCI on NVMe, so RAID0 is sufficient [inference].
- User data: AL2023 uses `NodeConfig` YAML. Bottlerocket uses TOML [doc] [src]. The two formats are not interchangeable. One family for all nodes gives one format [inference].
- Device plugin: on Bottlerocket the AMI runs the device plugin. The Flux device plugin DaemonSet in `plan.md` must then skip the Bottlerocket nodes, or the lab disables one of the two [inference].
- Debugging: Bottlerocket has no SSH server and no shell. You use the SSM control container or the admin container [doc]. AL2023 has a normal shell [inference].
- DRA: EKS supports DRA "only by managed node groups with AL2023 and Bottlerocket NVIDIA optimized AMIs, not with Karpenter" (AI/ML compute) [doc]. The lab uses the device plugin, so this does not block either family [inference].
- This note found no kernel or containerd setting that vLLM needs and that only one family has [unverified].

## Recommendation (not a decision)

Use AL2023 for the system node and for the GPU nodes. Pin the GPU nodes to `al2023@v20261112`. The reasons:

1. The lab plan already pins the AL2023 GPU AMI and installs the device plugin with Flux. AL2023 needs no change to the plan.
2. The AWS self-managed Karpenter guide uses AL2023. It needs only `FastImagePull: true` and `instanceStorePolicy: RAID0`, and RAID0 moves the SOCI data to the NVMe by default.
3. One family gives one user data format for Terraform and Karpenter.
4. The device plugin stays a part that the lab installs and can see. This agrees with the aim of ADR 0002 to learn the parts.
5. A shell on the node helps the Day 5 test of SOCI with an image volume. No source shows that this works on either family.
6. The only measured pull gain of Bottlerocket comes from one sample with different settings. AWS gives no boot time number for either family.

Keep Bottlerocket as a Day 5 measurement: add a second `EC2NodeClass` with `bottlerocket@<version>`, the four SOCI values above and RAID0. Exclude it from the Flux device plugin DaemonSet. Then compare node ready time and image pull time with AL2023 on the same g6e.xlarge.

Check before Day 3: the Bottlerocket alias version string, the Bottlerocket NVIDIA variant selection by Karpenter and the Bottlerocket driver patch version. These need the karpenter.sh and bottlerocket.dev pages from the host.
