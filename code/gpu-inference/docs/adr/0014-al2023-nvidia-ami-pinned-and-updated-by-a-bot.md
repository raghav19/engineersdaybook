---
status: accepted
---

# AL2023 on all nodes, and a pinned NVIDIA AMI that a bot updates

A GPU node needs a kernel driver for the GPU and a container runtime that gives the GPU to a pod. The node AMI decides where these parts come from, how fast a node starts and pulls images, and how the node gets updates. The research is in [`eks-gpu-ami-family.md`](../../../../docs/research/eks-gpu-ami-family.md) and [`eks-ami-pin-bot.md`](../../../../docs/research/eks-ami-pin-bot.md).

## Decision

- **System node**: the EKS-optimized Amazon Linux 2023 (AL2023) AMI for arm64 (`AL2023_ARM_64_STANDARD`), in the Terraform managed node group.
- **GPU nodes**: the EKS-optimized AL2023 NVIDIA AMI. It is AL2023 with three NVIDIA parts already installed. They are the GPU driver (R580 for the L40S and the L4), the CUDA user mode driver and the NVIDIA container toolkit. The toolkit lets containerd give a GPU to a pod. AWS releases new versions often: three from 14 Nov to 9 Dec.
- **Selection**: the `EC2NodeClass` pins one release: `amiSelectorTerms: [{alias: al2023@v20261204}]`. For a GPU instance type, Karpenter selects the NVIDIA variant of that release. For other types, it selects the standard variant.
- **Updates**: a bot opens a PR for each new release. A scheduled GitHub Actions workflow reads the SSM public parameter `/aws/service/eks/optimized-ami/<k8s>/amazon-linux-2023/x86_64/nvidia/recommended/release_version`. If the release is newer than the pin, the workflow changes the pin and opens a PR. You read the release notes and merge. No automerge.
- **Bot credentials**: GitHub OIDC and an IAM role that allows only `ssm:GetParameter` on that parameter. The `account` component holds the role ([ADR 0015](0015-config-as-flat-data-and-one-folder-for-each-component.md)). The workflow opens the PR with a token that is not `GITHUB_TOKEN`, because a PR from `GITHUB_TOKEN` starts no CI run.
- **Rollout**: Flux applies the new `EC2NodeClass`. Karpenter marks the old nodes as drifted and replaces them. A NodePool disruption budget (`reasons: [Drifted]`, `nodes`, `schedule` with `duration`) limits the replacement and stops it during a test run.
- **The NVIDIA device plugin**: not in the AL2023 AMI. Flux installs it as a DaemonSet. It tells Kubernetes how many GPUs each node has.
- **Node settings**: `FastImagePull: true` in the `NodeConfig` turns on SOCI parallel pull. `instanceStorePolicy: RAID0` puts the containerd and SOCI data on the local NVMe disk.

## Considered options

- **`al2023@latest`.** Karpenter takes each new AMI with no PR. Karpenter calls it "not recommended for production environments": a new driver reaches the nodes with no review. The owner rejected it.
- **Renovate on the GitHub releases of `awslabs/amazon-eks-ami`.** It needs no AWS credentials, and it has `minimumReleaseAge`. But Karpenter reads the SSM parameter, not the GitHub release, and it skips a variant with no parameter without an error. The time from a GitHub release to the SSM parameter of the Region is not checked. A bot that reads the SSM parameter sees the same value as Karpenter.
- **Bottlerocket.** The AMI also has the device plugin, and one AWS sample pulled a 9.35 GB image faster (23.2 s against 39.6 s, with different settings). But the user data is TOML, not `NodeConfig`. Bottlerocket has no shell for the SOCI checks. The device plugin in the AMI hides a part that this lab wants to learn (ADR 0002). Day 4 can compare it on the same g6e.xlarge.
- **EKS Auto Mode.** It selects Bottlerocket and updates the nodes itself. ADR 0002 rejects it.

## Consequences

- AWS does not change a released AMI. A security fix comes only in a new release with a new AMI ID. So a node gets a fix only after you merge the PR of the bot.
- The bot must wait some days after a release, so that AWS can pull back a bad AMI. The workflow must do this itself: it has no `minimumReleaseAge`.
- The pin `v20261204` has the NVIDIA container toolkit 1.20.2-1. It can stop GPU pods with `hostUsers: false`. The lab uses no `hostUsers: false`. Read this kind of issue in the release notes before each merge.
- Each lab day uses the same driver until you merge an update. So the TTFT numbers of two days compare cleanly. Record the AMI ID and the driver version with each test result.
- TODO: check the parameter path and the value form (`1.37.3-20261204`) with `aws ssm get-parameter` on the host. The alias version is `v` and the part after the `-`.
