# Karpenter with the KWOK provider on k3s

Question: Can Karpenter run on a local k3s cluster with KWOK fake nodes? Can a learner practice there all Karpenter features, up to an EKS Auto Mode setup? What must the setup do, and where do the docs and the code differ?
Related: [kubernetes-manifest-harness](kubernetes-manifest-harness.md): uses the KWOK provider to stub the GPU nodes on a kind preview cluster. Karpenter KWOK on kind is not tested; this note measured it on k3d.
Related: [karpenter-eks-design-rules](karpenter-eks-design-rules.md): adds the EKS install facts, the label rules and the spread domain rules, measured on the same lab.
Related: [eks-ami-pin-bot](eks-ami-pin-bot.md): agrees with the drift and budget facts. It adds the budget fields from the source and the `AMIDrift` check.

Research date: 2026-12-07.

Versions read (primary sources):

- `kubernetes-sigs/karpenter` tag `v1.15.2` (released 2026-12-04, commit `8987374`): `kwok/`, `hack/install-kwok.sh`, `hack/kwok/stages/`, `Makefile`, `kwok/charts/`, `pkg/controllers/state/cluster.go`, `pkg/controllers/disruption/repair.go`, `pkg/controllers/disruption/types.go`.
- `aws/karpenter-provider-aws` tag `v1.15.3`, `website/content/en/docs/`: `concepts/{nodepools,disruption,scheduling,nodeclaims,capacitybuffers,nodeoverlays}.md`, `reference/{settings,metrics}.md`, `upgrading/compatibility.md`.
- `kubernetes-sigs/kwok` `v0.8.0` (released 2026-06-23), through the Karpenter install script.
- EKS user guide pages: [automode](https://docs.aws.amazon.com/eks/latest/userguide/automode.html), [create-node-pool](https://docs.aws.amazon.com/eks/latest/userguide/create-node-pool.html), [auto-upgrade](https://docs.aws.amazon.com/eks/latest/userguide/auto-upgrade.html), [set-builtin-node-pools](https://docs.aws.amazon.com/eks/latest/userguide/set-builtin-node-pools.html). Read on 2026-12-07. The pages have no version.

Evidence tags: **[doc]** a docs page. **[src]** source code at the tag, with the path. **[measured]** I ran it on a k3d cluster with the image `rancher/k3s:v1.37.2-k3s1`. **[inference]** my own conclusion.

In this note, "K" means `https://github.com/kubernetes-sigs/karpenter/blob/v1.15.2/`. The project that uses these facts is [`code/karpenter-kwok`](../../code/karpenter-kwok/README.md).

## Answer

1. **Yes.** Karpenter v1.15.2 with its KWOK provider runs on k3s v1.37.2. All 13 labs in `code/karpenter-kwok` passed. [measured]
2. **No public image.** The KWOK provider lives in K`kwok/`. The `Makefile` builds it with `ko build sigs.k8s.io/karpenter/kwok` and pushes it to `KWOK_REPO`. The default repo is an ECR registry. [src] I found no published image. [inference]
3. **Registry.** k3s v1.37.2 (containerd `2.3.7-k3s1`) pulled `localhost:5000/karpenter-kwok:v1.15.2` over plain HTTP with no `registries.yaml` and no sudo. [measured]
4. **KWOK install.** K`hack/install-kwok.sh` pins KWOK `v0.8.0`. It installs one controller (`kwok-controller-a`) in `kube-system`, which manages only nodes with `kwok-partition=a`. It also applies `stage-fast.yaml` and K`hack/kwok/stages/`. [src]
5. **Compatibility.** The compatibility matrix lists Kubernetes up to 1.36 (Karpenter >= 1.13). [doc] v1.15.2 ran on 1.37.2 with no error. [measured]

## The KWOK provider

- **Instance types.** K`kwok/cloudprovider/instance_types.json` has 144 types. Families: `c`, `s`, `m` (2, 4 and 8 GiB a CPU). Sizes: 1x to 256x. Both arch and both OS. Zones: `test-zone-a` to `test-zone-d`. Spot and on-demand. Spot is about 30% cheaper. arm64 has the same price as amd64. [src]
- **Labels.** Each node gets `eks-node-viewer/instance-price` (the list price at launch), `kwok.x-k8s.io/node=fake` and `kwok-partition`. [src] K`kwok/cloudprovider/cloudprovider.go`
- **No provider drift.** `IsDrifted` returns `""`. Only core drift works: NodePool template hash and requirements. [src]
- **Node capacity.** `toNode` sets `Capacity` to the NodeClaim resource requests, and `Allocatable` to the instance type allocatable. So `NodePool.status.resources` adds up the pod requests at launch, not the instance sizes. [src] [measured]
- **Boot delay.** `KWOKNodeClass.spec.nodeRegistrationDelay` delays the node object. [src]
- **Repair policies.** `Ready=False` or `Unknown` for 10 minutes: replace. `KWOKUnhealthy=True` for 30 seconds: replace, grace 45s. `KWOKRebootRequired=True` for 30 seconds: reboot. [src]
- **Fault injection.** The stage `node-unhealthy` matches the label `kwok.x-k8s.io/stage=unhealthy` and stops KWOK from resetting the conditions. [src] K`hack/kwok/stages/node-unhealthy.yaml`
- **Metrics.** The KWOK build exports no `karpenter_cloudprovider_*` metrics. [measured]

## The chart

- The KWOK chart builds `FEATURE_GATES` from `StaticCapacity`, `SpotToSpotConsolidation`, `NodeRepair`, `CapacityBuffer` and `PodDeletionCostManagement`. It has no `NodeOverlay` switch. [src] K`kwok/charts/templates/deployment.yaml`
- Helm 4 uses server-side apply. It rejects a second `FEATURE_GATES` entry in `controller.env` with "duplicate entries for key". [measured] The project adds the switch to the template with `sed`. [measured]

## Where the docs and the code differ

- **CapacityBuffer version.** The docs page shows `autoscaling.x-k8s.io/v1alpha1`. [doc] The v1.15.2 CRD serves only `v1beta1`. [src] [measured]
- **Repair.** The docs describe a repair controller that bypasses drain and grace periods. [doc] In v1.15.2, K`pkg/controllers/disruption/repair.go` makes repair a disruption method with the reason `Unhealthy`. It uses budgets, pre-spins replacements, and honors the annotation `karpenter.sh/do-not-repair`. The old controller stays behind `--legacy-node-repair`. [src]
- **Repair threshold.** Repair stops when unhealthy nodes are more than 20% of the NodePool, rounded up (`GetScaledValueFromIntOrPercent(..., true)`). With 6 nodes the threshold is 2. Karpenter repaired 2 broken nodes. 3 broken nodes gave `NodeRepairBlocked`. [src] [measured]
- **CapacityBuffer replicas.** The docs say Karpenter takes the maximum of `replicas` and `percentage`. [doc] The CRD field help says "the minimum of the two". [src] Not tested.

## Consolidation timing

- `Cluster.ConsolidationState` returns a new state at least every 5 minutes. A pass that finds nothing marks the state as consolidated. [src] K`pkg/controllers/state/cluster.go:649`
- A node that becomes consolidatable after that pass (its `consolidateAfter` ended) does not start a new pass. A NodePool change calls `MarkUnconsolidated`. [src] K`pkg/controllers/state/informer/nodepool.go:78`
- Effect: with `consolidateAfter: 30s`, the last packing step waited about 5 minutes. With `0s`, 4 nodes packed into 2 in about 80 seconds. [measured]
- The default budget is 10% of the nodes, rounded up. Empty nodes went one at a time, about 25 seconds apart. [doc] [measured]
- Consolidation policies in v1.15: `WhenEmpty`, `Balanced`, `WhenEmptyOrUnderutilized`. [doc]

## Measured behavior

- **Drift.** A change of a NodePool template label marked all 6 NodeClaims `Drifted` within 15 seconds. With budget `nodes: "1"`, 5 nodes rolled in about 90 seconds. A node with a `do-not-disrupt` pod rolled after its `terminationGracePeriod` of 2 minutes. [measured]
- **Expiry.** With `expireAfter: 3m`, the node went at exactly 3 minutes, with a `nodes: "0"` budget. The 4 pods were Pending until a new node registered. The log line `deleting expired nodeclaim` is debug level (`V(1)`). At info level, use the event `TerminationGracePeriodExpiring` or `karpenter_nodeclaims_disrupted_total{reason="expired"}`. [measured] [src] K`pkg/controllers/nodeclaim/expiration/controller.go:86`
- **Budget window.** A window budget gave the event `No allowed disruptions for disruption reason Empty due to blocking budget`. [measured]
- **NodeOverlay.** A `-20%` arm64 overlay made consolidation replace a `c-16x-amd64` node with `c-16x-arm64`. `karpenter_nodepools_cost_total` went from 0.434 to 0.347. The node price label stayed at 0.434. [measured]
- **Static NodePool.** `kubectl scale nodepool ingress --replicas=8` with `limits.nodes: 5` gave 5 nodes. [measured]
- **Auto Mode copy.** Two NodePools with 10% budgets rolled 6 nodes in about 90 seconds after a template label change, with 0 pending pods. [measured]

## EKS Auto Mode

- Auto Mode relies on Karpenter auto scaling. It uses the `karpenter.sh/v1` NodePool with a `NodeClass` in group `eks.amazonaws.com`, and other labels than Karpenter. [doc]
- Built-in pools `system` (taint `CriticalAddonsOnly`, amd64 and arm64) and `general-purpose` (amd64). On-demand, C, M and R families, generation 5 or newer, budget 10%, not editable. [doc]
- Default `expireAfter: 336h`. `expireAfter + terminationGracePeriod` at most 21 days. `Never` is not allowed. [doc]
- A control-plane upgrade marks nodes as drifted. A new AMI comes out about once a week. Budgets delay but do not prevent a replacement. At 21 days, nodes go without waiting for budgets or PDBs. [doc]
- The pages do not say "node auto repair". They say that Auto Mode handles health events and status check failures. [doc]

## Open items

- I did not test spot-to-spot consolidation or the `Balanced` policy.
- I did not test a Karpenter controller upgrade (CRDs first, then the chart).
- I did not read any blog or video. The facts above come from the code, the docs and the test runs.
