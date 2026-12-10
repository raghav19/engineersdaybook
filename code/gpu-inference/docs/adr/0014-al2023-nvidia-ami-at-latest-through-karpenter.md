---
status: accepted
---

# AL2023 on all nodes, and the latest NVIDIA AMI through Karpenter

A GPU node needs a kernel driver for the GPU and a container runtime that gives the GPU to a pod. The node AMI decides where these parts come from, how fast a node starts and pulls images, and how the node gets updates. The research is in [`eks-gpu-ami-family.md`](../../../../docs/research/eks-gpu-ami-family.md).

## Decision

- **System node**: the EKS-optimized Amazon Linux 2023 (AL2023) AMI for arm64 (`AL2023_ARM_64_STANDARD`), in the Terraform managed node group.
- **GPU nodes**: the EKS-optimized AL2023 NVIDIA AMI. It is AL2023 with three NVIDIA parts already installed. They are the GPU driver (R580 for the L40S and the L4), the CUDA user mode driver and the NVIDIA container toolkit. The toolkit lets containerd give a GPU to a pod. AWS releases new versions often: three from 14 Nov to 9 Dec.
- **Selection**: the `EC2NodeClass` has `amiSelectorTerms: [{alias: al2023@latest}]`. For a GPU instance type, Karpenter selects the NVIDIA variant. For other types, it selects the standard variant.
- **Updates**: Karpenter does them. When AWS releases a new AMI, `@latest` points to it. Each new node gets the new AMI. Karpenter marks the old nodes as drifted and replaces them. A NodePool disruption budget stops the drift replacement during a test run, so a test does not lose its GPU node.
- **The NVIDIA device plugin**: not in the AL2023 AMI. Flux installs it as a DaemonSet. It tells Kubernetes how many GPUs each node has.
- **Node settings**: `FastImagePull: true` in the `NodeConfig` turns on SOCI parallel pull. `instanceStorePolicy: RAID0` puts the containerd and SOCI data on the local NVMe disk.

## Considered options

- **Pin to one AMI release, for example `al2023@v20261112`.** This was the first proposal. Each day uses the same driver, so the TTFT numbers of two days compare cleanly. The reason for that release: the toolkit 1.20.2-1 in later AMIs can stop GPU pods with `hostUsers: false`. The lab uses no `hostUsers: false`. Updates are manual: you change the pin in Git.
- **Bottlerocket.** The AMI also has the device plugin, and one AWS sample pulled a 9.35 GB image faster (23.2 s against 39.6 s, with different settings). But the user data is TOML, not `NodeConfig`. Bottlerocket has no shell for the SOCI checks. The device plugin in the AMI hides a part that this lab wants to learn (ADR 0002). Day 4 can compare it on the same g6e.xlarge.
- **EKS Auto Mode.** It selects Bottlerocket and updates the nodes itself. ADR 0002 rejects it.

## Consequences

- The lab is new each day (ADR 0003), so each day starts on the latest AMI. Drift replacement matters only when AWS releases an AMI during a lab day.
- A new AMI can change the driver, and the driver can change TTFT. Record the AMI ID and the driver version with each test result. If two days have different drivers, say so next to the numbers.
- AWS does not change a released AMI. A security fix comes only in a new release with a new AMI ID. So a pinned node gets no fixes until the pin changes.
- Karpenter calls `@latest` "not recommended for production environments". In production, pin the release in Git, and let a bot open a pull request for each new AMI. The update stays automatic, and each new AMI goes through a test environment first. Renovate can do this with no AWS credentials: a regex manager on the pin, the `github-releases` datasource on `awslabs/amazon-eks-ami`, `loose` versioning, `minimumReleaseAge` and no automerge ([`eks-ami-pin-bot.md`](../../../../docs/research/eks-ami-pin-bot.md)). A human reads the release notes before the merge.
- The NodePool disruption budget uses `reasons: [Drifted]`, `nodes`, and `schedule` with `duration` (cron in UTC). When more than one budget is active, Karpenter uses the most restrictive one (`eks-ami-pin-bot.md`, from the Karpenter source).
