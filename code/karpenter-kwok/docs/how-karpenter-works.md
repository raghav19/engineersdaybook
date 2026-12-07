# How Karpenter works on k3s with KWOK

## The idea

- Pods ask for CPU and memory. When no node has room, the pods stay `Pending`.
- Karpenter reads the pending pods, simulates the scheduler, and buys the cheapest node that fits them. It buys a node for the pods, not for a node group.
- Later, Karpenter removes or replaces nodes. It does this to save money (consolidation), to apply a new config (drift), to limit node life (expiration) or to fix a node (repair).
- A cloud provider plugin makes the real machines. Here the plugin is KWOK: it makes fake nodes with no kubelet, so the labs cost nothing and a node "boots" in 10 seconds.

## The picture

```mermaid
flowchart LR
  pods[Pending pods] --> karpenter[Karpenter controller]
  nodepool[NodePool] --> karpenter
  karpenter --> nodeclaim[NodeClaim]
  nodeclaim --> provider[KWOK cloud provider]
  provider --> node[Fake node]
  kwok[KWOK controller] -->|fakes kubelet status| node
  node --> pods
```

## The cast

In the k3s cluster:

- **Karpenter controller** (`kube-system/karpenter`): provisions and disrupts nodes. Its image contains the KWOK cloud provider.
- **KWOK controller** (`kube-system/kwok-controller-a`): acts as the kubelet for fake nodes. It marks nodes `Ready` and pods `Running`.
- **NodePool** (cluster-scoped): the rules for a group of nodes. Requirements, taints, limits, disruption and budgets.
- **KWOKNodeClass** `default`: the cloud settings of a node. Here only the boot delay.
- **NodeClaim**: Karpenter's request for one machine. One NodeClaim gives one node.
- **The real k3s node**: runs Karpenter, KWOK and your other workloads. Lab pods never run on it.

On the host:

- **Registry** `karpenter-lab-registry` on `127.0.0.1:5000`: holds the Karpenter KWOK image. The k3s containerd pulls it from `localhost`.

## The flow in phases

### Setup (once)

```mermaid
flowchart LR
  git[Karpenter source v1.15.2] --> ko[ko build]
  ko --> registry[Local registry]
  git --> kwokinstall[KWOK install script]
  kwokinstall --> cluster[k3s cluster]
  registry --> helm[Helm chart]
  helm --> cluster
```

`just up` clones the pinned Karpenter source, builds the image with `ko`, installs KWOK v0.8.0 and installs Karpenter with Helm. No public image of the KWOK build exists, so you build it.

### Provisioning (each time pods wait)

```mermaid
sequenceDiagram
  participant S as kube-scheduler
  participant K as Karpenter
  participant P as KWOK provider
  participant W as KWOK controller
  S->>S: pod Unschedulable
  K->>K: batch pods (1s idle, 10s max)
  K->>K: simulate, pick cheapest fit
  K->>P: create NodeClaim
  P->>W: node object after 10s
  W->>S: node Ready
  S->>S: bind pods
```

Karpenter collects the pending pods in a short batch window. It adds the pod requirements to each NodePool, by weight, and picks the cheapest instance type that fits. The node joins with the taint `karpenter.sh/unregistered`, and Karpenter removes it at registration.

### Disruption (while the cluster runs)

```mermaid
sequenceDiagram
  participant K as Karpenter
  participant N as Old node
  participant R as New node
  participant A as Pods
  K->>K: find candidate, check budget
  K->>N: taint karpenter.sh/disrupted
  K->>R: launch replacement (if needed)
  K->>A: evict (obeys PDBs)
  A->>R: reschedule
  K->>N: delete
```

Graceful methods (consolidation and drift) obey budgets, PDBs and `do-not-disrupt`, and start the replacement first. Repair in v1.15 also obeys budgets. Expiration is forceful: it ignores budgets and does not start a replacement first.

## Lifetimes

- **Batch window**: 1 second with no new pod, at most 10 seconds.
- **`consolidateAfter`**: how long a node must stay without pod changes before consolidation looks at it.
- **Consolidation recheck**: Karpenter checks a quiet cluster again at least every 5 minutes. A NodePool change starts a check at once.
- **`expireAfter`**: the most time a node lives. Default `720h`. Changing it drifts existing nodes.
- **`terminationGracePeriod`**: the most time a drain takes. Then Karpenter deletes the remaining pods.
- **Repair toleration**: set by the provider. KWOK: 30 seconds for `KWOKUnhealthy`, 10 minutes for `Ready=False`.

## Why the design looks like this

- KWOK instead of real VMs: every Karpenter decision is real, but the nodes cost nothing and boot in seconds.
- A local registry instead of a public image: Karpenter publishes no KWOK image. The k3s containerd pulls from `localhost` over plain HTTP with no config.
- The `karpenter-lab` label and taint: other workloads on your cluster stay off the fake nodes, and lab pods stay off the real node.
- Feature gates on (`NodeRepair`, `StaticCapacity`, `CapacityBuffer`, `NodeOverlay`, `SpotToSpotConsolidation`): the labs show the alpha features. The KWOK chart has no switch for `NodeOverlay`, so `just` adds one.
- `pause` containers: KWOK never runs a container, so the image does not matter.

## The names

- **Consolidation**: remove or replace nodes to lower the cost.
- **Drift**: a NodeClaim no longer matches its NodePool or NodeClass. Karpenter replaces it.
- **Expiration**: a node reached `expireAfter`.
- **Budget**: the number or share of nodes that Karpenter may disrupt at one time, per reason (`Empty`, `Underutilized`, `Drifted`).
- **Offering**: one instance type in one zone with one capacity type and one price.
- **KWOK instance types**: `<family>-<cpus>x-<arch>-<os>`. Family `c` has 2 GiB a CPU, `s` 4 GiB, `m` 8 GiB. Zones are `test-zone-a` to `test-zone-d`. Spot is about 30% cheaper than on-demand. Some prices for amd64 or arm64, on-demand and spot, per hour:
  - `c-2x`: 2 CPUs, 4 GiB, $0.054 and $0.038.
  - `c-4x`: 4 CPUs, 8 GiB, $0.109 and $0.076.
  - `c-8x`: 8 CPUs, 16 GiB, $0.217 and $0.152.
  - `m-4x`: 4 CPUs, 32 GiB, $0.134 and $0.094.
  - `c-16x`: 16 CPUs, 32 GiB, $0.434 and $0.304.
- **Allocatable**: the part of a node that pods can use. A 4-CPU KWOK node has 3.9 allocatable CPUs.

## Where each part is in the repo

- [`justfile`](../justfile): setup, reset, status, cost, metrics, break and heal.
- [`setup/karpenter-values.yaml`](../setup/karpenter-values.yaml): the Helm values and feature gates.
- [`labs/base/`](../labs/base/): the `lab` namespace, the KWOKNodeClass and the `inflate` deployment.
- [`labs/`](../labs/): one folder for each lab.

## What comes next

Read [From KWOK to EKS](from-kwok-to-eks.md). Then start [lab 01](../labs/01-first-node/README.md).
