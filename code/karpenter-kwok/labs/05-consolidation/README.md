# Lab 05: Consolidation cuts the bill

Time: 10 minutes. Level: intermediate. Track: FinOps.

## Scenario

A traffic peak ends. The deployment scales from 20 to 6 replicas, but the nodes stay half empty and you still pay for them. You compare the careful policy `WhenEmpty` with the cost-first policy `WhenEmptyOrUnderutilized`.

## Predict

1. 20 pods of 1 CPU on 4-CPU nodes (3 pods a node). How many nodes?
2. You scale to 6 pods with `WhenEmpty`. How many nodes stay?
3. You switch to `WhenEmptyOrUnderutilized`. How many nodes stay?

## Run

1. Read [`nodepool.yaml`](nodepool.yaml): it allows only 4-CPU nodes and starts with `WhenEmpty`. Make the peak:

   ```sh
   kubectl apply -f labs/05-consolidation/nodepool.yaml
   kubectl -n lab scale deploy inflate --replicas=20
   ```

   After about 35 seconds, `just cost` shows 7 nodes at $0.76 an hour.

2. End the peak. Watch for about 2 minutes:

   ```sh
   kubectl -n lab scale deploy inflate --replicas=6
   kubectl get events --field-selector involvedObject.kind=Node -w | grep -E 'Disrupting|Unconsolidatable'
   ```

   ```text
   Unconsolidatable   NodePool "general" has consolidation policy WhenEmpty, but node is not empty
   Disrupting Node: Empty
   Disrupting Node: Empty
   ```

   The empty nodes go one at a time, about 25 seconds apart. The half-full nodes stay: about 4 nodes and $0.434 an hour for 6 pods. Press Ctrl-C.

3. Switch to the cost-first policy:

   ```sh
   kubectl patch nodepool general --type merge \
     -p '{"spec":{"disruption":{"consolidationPolicy":"WhenEmptyOrUnderutilized","consolidateAfter":"0s"}}}'
   ```

   Run `just cost` every 20 seconds. In about 80 seconds you see 2 nodes at $0.217 an hour. The events show `Disrupting Node: Underutilized`.

4. Read the metrics of the decisions:

   ```sh
   just metrics karpenter_voluntary_disruption_decisions_total
   ```

## Why

- Consolidation has three methods, in this order: delete empty nodes, delete or replace several nodes at once, delete or replace one node. A replacement is always cheaper than what it removes.
- `WhenEmpty` removes a node only when no workload pod is on it. `WhenEmptyOrUnderutilized` also moves pods off a node when the other nodes have room, then removes it.
- A third policy, `Balanced`, acts only when the savings are worth the pod moves.
- The empty nodes went one at a time because of the default budget: 10% of the nodes, rounded up. 10% of 7 is 1. Lab 07 changes budgets.
- `consolidateAfter` is how long a node must be stable, with no pod added or removed, before it can be a candidate. A longer value means less churn and a later saving.
- Karpenter checks a quiet cluster again at least every 5 minutes. A change to the NodePool starts a new check at once. That is why step 3 also sets `consolidateAfter: 0s`. With `30s`, the last move can come up to 5 minutes later.

## Check yourself

<details><summary>1. Why did the step 2 nodes not go, when 6 pods fit in 2 nodes?</summary>

`WhenEmpty` never moves running pods. Each of the 4 nodes still had at least one pod.
</details>

<details><summary>2. Which workloads need care before you turn on `WhenEmptyOrUnderutilized`?</summary>

Workloads with a single replica, long start-up or in-memory state. Protect them with a PDB or the `karpenter.sh/do-not-disrupt` annotation (lab 06).
</details>

## On EKS

- Consolidation also replaces an on-demand node with a cheaper type when the load gets smaller.
- For spot nodes, a spot-to-spot replacement needs the `SpotToSpotConsolidation` feature gate and at least 15 cheaper instance types. This lab turns the gate on.

Next: [lab 06](../06-protect-pods/README.md). Run `just reset` first.
