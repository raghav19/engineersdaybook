# From KWOK to EKS

## The idea

- The Karpenter core is the same on KWOK and on AWS: NodePools, NodeClaims, scheduling, consolidation, drift, expiration, budgets and repair.
- Only the cloud provider part changes: the NodeClass, the instance types, the prices and the interruption events.
- This doc maps each lesson to EKS, and lists what KWOK cannot show.

## The cast on EKS

- **Karpenter controller**: the AWS build (`karpenter-provider-aws`). It runs on a node that Karpenter does not manage, or on Fargate.
- **EC2NodeClass** (`karpenter.k8s.aws/v1`): the AMI (`amiSelectorTerms`), subnets, security groups, IAM role, block devices, kubelet settings and tags.
- **IAM**: a role for the controller (EKS Pod Identity or IRSA) and a node role for the instances.
- **SQS interruption queue** with EventBridge rules: spot interruptions, rebalance, health and stop events.
- **EC2 Fleet**: Karpenter calls `CreateFleet` with the `price-capacity-optimized` strategy for spot.

## Lesson by lesson

- **01 first node**: the same flow. A real node needs 30 to 60 seconds.
- **02 right-size**: use `karpenter.k8s.aws/instance-category`, `instance-family`, `instance-cpu`, `instance-generation`.
- **03 placement**: zones come from the subnets of the `EC2NodeClass`.
- **04 spot fallback**: real spot interruptions come with a 2-minute notice through SQS.
- **05 consolidation**: the same, with real AWS prices.
- **06 protect pods**: the same.
- **07 budgets**: the same.
- **08 drift**: change `amiSelectorTerms`, for example `alias: al2023@v20241011`. A new AMI behind `@latest` also starts a drift.
- **09 expiry**: the same.
- **10 repair**: the EKS node monitoring agent sets the conditions.
- **11 headroom**: the same APIs.
- **12 FinOps**: prices come from the AWS Pricing API. Tag the nodes for cost allocation.
- **13 Auto Mode**: see below.

## EKS Auto Mode

AWS runs Karpenter for you. Facts from the EKS user guide:

- Auto Mode relies on Karpenter for node scaling. It uses the `karpenter.sh/v1` NodePool API, with its own `NodeClass` (group `eks.amazonaws.com`) and its own labels.
- Two built-in NodePools: `system` (taint `CriticalAddonsOnly`, amd64 and arm64) and `general-purpose` (amd64). Both are on-demand, families C, M and R, generation 5 or newer. You cannot edit them. You can only enable or disable them.
- Both built-in pools use a budget of 10% of the nodes.
- Default `expireAfter: 336h` (14 days). `expireAfter + terminationGracePeriod` cannot pass 21 days. `Never` is not allowed.
- After a control-plane upgrade, Auto Mode marks the nodes as drifted and replaces them. A new Auto Mode AMI comes out about once a week, and it also starts a drift.
- Budgets can delay a replacement but cannot prevent it. At 21 days AWS terminates a node without waiting for budgets or PDBs.
- Sources: [automode](https://docs.aws.amazon.com/eks/latest/userguide/automode.html), [create-node-pool](https://docs.aws.amazon.com/eks/latest/userguide/create-node-pool.html), [auto-upgrade](https://docs.aws.amazon.com/eks/latest/userguide/auto-upgrade.html), [set-builtin-node-pools](https://docs.aws.amazon.com/eks/latest/userguide/set-builtin-node-pools.html).

## What KWOK cannot show

- Spot interruptions, rebalance and EC2 health events. They need the AWS SQS queue.
- Real AMI drift and `EC2NodeClass` drift. The KWOK provider returns no provider drift. The lessons use template changes.
- Real boot time, image pulls, DaemonSet start-up and the kubelet. KWOK fakes the status.
- Real capacity errors (`InsufficientInstanceCapacity`) and price changes.
- The `karpenter_cloudprovider_*` metrics.
- Node capacity: a KWOK node reports the pod requests of its launch as capacity. So the NodePool `status.resources` is not the instance size.

## What comes next

Start [lesson 01](../lessons/0001-first-node.html), or read [the resume notes](resume.md).
