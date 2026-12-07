# Resume notes

Write only what you did and can explain. Each line below matches a lesson.

## Resume lines

- Built a Karpenter v1.15 lab on k3s with the KWOK cloud provider. Built the controller image from source with `ko`.
- Designed weighted spot and on-demand NodePools with CPU limits. Cut the modeled cost of a 20-pod workload by 20% against all on-demand.
- Tuned consolidation (`WhenEmpty`, `WhenEmptyOrUnderutilized`, `consolidateAfter`). Packed 7 nodes into 2 after a peak, and cut the modeled cost by 71%.
- Rolled node image upgrades with drift and disruption budgets, with zero pending pods. Used `terminationGracePeriod` so that `do-not-disrupt` pods cannot block security patches.
- Set maximum node lifetime (`expireAfter`), change windows (cron budgets) and node auto repair with its 20% safety threshold.
- Modeled an EKS Auto Mode setup (built-in NodePools, 10% budgets, 14-day expiry) and ran a control-plane upgrade game day.
- Modeled a Savings Plan discount with a NodeOverlay. Tracked cost with `karpenter_nodepools_cost_total` and cluster utilization metrics.

The cost numbers come from the KWOK price list, not from a bill. Say "modeled" in an interview.

## Interview questions

<details><summary>How is Karpenter different from the Cluster Autoscaler?</summary>

The Cluster Autoscaler grows node groups of fixed instance types. Karpenter has no node groups: it picks an instance type for each batch of pending pods, and it consolidates and replaces nodes on its own.
</details>

<details><summary>A pod is Pending and Karpenter does nothing. What do you check?</summary>

The pod events, the Karpenter log (`could not schedule pod`), the NodePool requirements and taints, the NodePool limits, and whether the NodePool and NodeClass are `Ready`.
</details>

<details><summary>How do you roll a new AMI with no downtime?</summary>

Change the AMI in the `EC2NodeClass`. Karpenter marks the nodes as drifted and replaces them one budget at a time, with the replacement first. PDBs protect the apps. `terminationGracePeriod` puts an upper limit on stuck drains.
</details>

<details><summary>Why do nodes not consolidate?</summary>

A blocking PDB, a `do-not-disrupt` pod, a zero budget, `consolidationPolicy: WhenEmpty`, a long `consolidateAfter`, or no cheaper option. Read the `Unconsolidatable` and `DisruptionBlocked` events.
</details>

<details><summary>Which disruption methods ignore budgets?</summary>

Expiration, interruption and manual deletion. Repair obeys budgets in v1.15, but it stops when more than 20% of a NodePool is unhealthy.
</details>
