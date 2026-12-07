# Lab 09: A maximum node lifetime

Time: 8 minutes. Level: advanced. Track: DevOps.

## Scenario

Compliance says that no node may live longer than 14 days, so every node gets the newest patches and loses its drift in config. EKS Auto Mode does the same: 14 days by default, 21 days at most. Here a node lives 3 minutes, so you can see the end of its life.

## Predict

1. The NodePool has `budgets: [{nodes: "0"}]`, which blocks all voluntary disruption. Does the node still go after 3 minutes?
2. Does Karpenter start the new node before the old one drains, as in drift?

## Run

1. Read [`nodepool.yaml`](nodepool.yaml): `expireAfter: 3m`, `terminationGracePeriod: 1m` and a zero budget. Create it with 4 pods:

   ```sh
   kubectl apply -f labs/09-expiry/nodepool.yaml
   kubectl -n lab scale deploy inflate --replicas=4
   ```

2. Check the age of the NodeClaim and the pods every 15 seconds:

   ```sh
   watch -n 15 'kubectl get nodeclaims; kubectl -n lab get pods --no-headers | awk "{print \$3}" | sort | uniq -c'
   ```

   A shortened test run, with the count of pending pods:

   ```text
   12:35:39  general-ntk6r (created 12:35:25)                              pending=0
   12:38:27  general-ntk6r (12:35:25)  general-x4lpb (created 12:38:26)    pending=4
   12:38:42  general-x4lpb (12:38:26)                                      pending=0
   ```

3. Read the events and the disruption metric:

   ```sh
   kubectl get events | grep TerminationGracePeriodExpiring
   just metrics karpenter_nodeclaims_disrupted_total | grep expired
   ```

   ```text
   TerminationGracePeriodExpiring   All pods will be deleted by 2026-12-07T12:39:25Z
   karpenter_nodeclaims_disrupted_total{...,nodepool="general",reason="expired",termination_mode="eventual"} 1
   ```

## Why

- Expiration is a forceful method. It starts when `expireAfter` has passed. Budgets cannot stop it.
- Unlike drift, expiration does not start a replacement first. The pods go `Pending`, and the normal provisioning makes a new node. The 4 pending pods show this gap.
- `terminationGracePeriod` is the most time a drain may take. The longest node life is `expireAfter + terminationGracePeriod`.
- A change to `expireAfter` in the NodePool does not change existing NodeClaims. It drifts them, and the replacements get the new value.
- A PDB can delay the drain, but only until the grace period ends.

## Check yourself

<details><summary>1. Why can pods go Pending at expiry, but not during drift?</summary>

Drift is graceful: it starts the replacement first. Expiry drains at once. Run enough replicas and PDBs to stay up during the gap.
</details>

<details><summary>2. Auto Mode limits `expireAfter + terminationGracePeriod` to 21 days. With a 24h grace period, what is the largest `expireAfter`?</summary>

480h (20 days).
</details>

## On EKS

- The Karpenter default is `expireAfter: 720h` (30 days). `Never` turns it off. Auto Mode does not allow `Never`.
- Use expiry for a hard lifetime limit, and drift for planned image updates.

Next: [lab 10](../10-node-repair/README.md). Run `just reset` first.
