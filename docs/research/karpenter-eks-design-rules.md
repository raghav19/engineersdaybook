# Karpenter on EKS: install, labels, zones and spread domains

Question: How do you install Karpenter on EKS in place of the Cluster Autoscaler? Where do the label values for NodePool requirements come from? How do subnets, the catalog, the NodePool and a topology spread decide the zones of the nodes?
Related: [gpu-inference-stack](gpu-inference-stack.md): lists the resources of the Karpenter v1.15 CloudFormation stack and how ACK can create them.
Related: [eks-gpu-ami-family](eks-gpu-ami-family.md): uses the alias form `family@version` to pin the AL2023 GPU AMI, and adds the latest release v1.15.4.
Related: [eks-ami-pin-bot](eks-ami-pin-bot.md): agrees with the `@latest` warning. It adds how the alias version becomes an SSM path, and how a bot updates the pin.

Research date: 2026-12-07.

Sources read (primary):

- karpenter.sh docs, v1.15 (the site has no versioned URL): [getting started](https://karpenter.sh/docs/getting-started/getting-started-with-karpenter/) (guide version v1.15.4), [migrating from Cluster Autoscaler](https://karpenter.sh/docs/getting-started/migrating-from-cas/), [NodeClasses](https://karpenter.sh/docs/concepts/nodeclasses/), [NodePools](https://karpenter.sh/docs/concepts/nodepools/), [Scheduling](https://karpenter.sh/docs/concepts/scheduling/), [Instance Types](https://karpenter.sh/docs/reference/instance-types/).
- EKS user guide: [AWS add-ons](https://docs.aws.amazon.com/eks/latest/userguide/workloads-add-ons-available-eks.html), [community add-ons](https://docs.aws.amazon.com/eks/latest/userguide/community-addons.html).
- `kubernetes-sigs/karpenter` tag `v1.15.2`: `pkg/apis/v1/labels.go`, `kwok/apis/v1alpha1/labels.go`, `pkg/scheduling/requirements.go`, `pkg/controllers/provisioning/scheduling/topology.go`, `pkg/controllers/provisioning/scheduling/topologygroup.go`, `kwok/cloudprovider/instance_types.json`.
- Lab runs on the host k3s cluster (v1.37.2) with Karpenter v1.15.2 and KWOK.

## Install and migration

- Karpenter installs with a Helm chart: "Karpenter is installed in clusters with a Helm chart." The chart is `oci://public.ecr.aws/karpenter/karpenter`. [doc]
- Karpenter is not in the EKS AWS add-ons list or the community add-ons list. [doc]
- The getting-started guide runs the controller on an EKS managed node group, or on Fargate profiles for `kube-system` and `karpenter`. [doc]
- The migration guide scales Cluster Autoscaler to 0 replicas (`kubectl scale deploy/cluster-autoscaler -n kube-system --replicas=0`). It does not remove the deployment. Its controller affinity keeps Karpenter off nodes with `karpenter.sh/nodepool`. [doc]

## EC2NodeClass

- An EC2NodeClass must have `role` or `instanceProfile`, and it must have `amiSelectorTerms`. An `alias` has the form `family@version`, and `@latest` is "not recommended for production environments". [doc]
- "If multiple subnets exist for a zone, the one with the most available IP addresses will be used." [doc]

## Labels and requirements

- The core well-known labels are in `WellKnownLabels`: `karpenter.sh/nodepool`, zone, region, instance type, arch, os, `karpenter.sh/capacity-type`, Windows build (`pkg/apis/v1/labels.go:204`). [src]
- The KWOK provider adds `karpenter.kwok.sh/instance-size`, `instance-family`, `instance-memory`, `instance-cpu` (`kwok/apis/v1alpha1/labels.go`). [src]
- The KWOK catalog has 144 types. Each type has spot and on-demand offerings in `test-zone-a` to `test-zone-d`. [src]
- A NodeClaim has the instance labels before the node exists. The node adds only `karpenter.sh/registered`, `karpenter.sh/initialized` and the two `beta.kubernetes.io` labels. [measured]
- A pod requirement on a custom key must match a key that the NodePool defines. Otherwise: `label "team" does not have known values` (`pkg/scheduling/requirements.go:185`). Well-known keys are exempt. [src] [measured]
- The docs say to define a custom key with `Exists` so that Karpenter applies the pod's value. A NodePool requirement `team In ["payments"]` also works, and the node gets `team=payments`. [doc] [measured]
- Operators: `In`, `NotIn`, `Exists`, `DoesNotExist`, `Gt`, `Lt`, `Gte`, `Lte`. [doc]
- `minValues` sets a minimum number of values that the scheduler must keep as options. The field is alpha. With `BestEffort` the scheduler relaxes it, and with `Strict` the NodePool fails. [doc]

## Registration taints

- A new KWOK node has the taints `karpenter.sh/unregistered` and `node.kubernetes.io/not-ready`. At registration, Karpenter removes `karpenter.sh/unregistered` and adds the NodePool taint. `not-ready` goes last. [measured]

## Zones and spread domains

- Karpenter builds the spread domains for each NodePool from the zones of the offerings of each allowed instance type, intersected with the NodePool requirements. It also adds each value of a NodePool requirement with `In`, whether or not an offering exists there (`topology.go:105`, `buildDomainGroups`). [src]
- A NodePool that lists `test-zone-e`, which has no offering, with `web` (4 replicas, `maxSkew: 1`, `DoNotSchedule`): 2 pods Running, 2 Pending. The Karpenter log asks for `topology.kubernetes.io/zone In [test-zone-e]`. With only `test-zone-a` and `test-zone-b`: 4 Running, 2 nodes in each zone. [measured]
- An existing node is also a domain. A leaked node in `test-zone-d` with 0 replicas blocked the spread in the same way. [measured]
- Karpenter supports `minDomains` (`topologygroup.go:317`). The Scheduling docs do not mention it. [src] [doc]
- `ScheduleAnyway` is a preference that Karpenter relaxes. The docs list it under "Preferences". [doc]
- After an insufficient-capacity error, Karpenter caches the result "for that instance type and zone for the next 3 minutes". [doc]
- For a pod with a persistent volume, "Karpenter automatically detects storage scheduling requirements and includes them in node launch decisions." [doc]

## Open item

- During one test, `just reset` left one `payments` node with the taint `karpenter.sh/unregistered` and no NodeClaim. A second run did not repeat it. The cause is not known. [measured]
