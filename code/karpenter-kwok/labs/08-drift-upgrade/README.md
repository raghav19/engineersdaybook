# Lab 08: Roll a node upgrade with drift

Time: 10 minutes. Level: advanced. Track: DevOps.

## Scenario

A new node image fixes a kernel CVE. On EKS, you change the AMI in the `EC2NodeClass`, or AWS publishes a new AMI for your alias. Every node must move to it, one at a time, with the web service up. One pod has `do-not-disrupt`, but the security team says that the patch cannot wait for it.

KWOK has no AMI. The label `image-version` in the NodePool template stands in for it: a change to the template is drift, as an AMI change is.

## Predict

1. You change `image-version` from `v1` to `v2`. How many nodes does Karpenter replace at one time?
2. Does Karpenter start the new node before or after it drains the old one?
3. What happens to the node with the `do-not-disrupt` pod?

## Run

1. Read [`nodepool.yaml`](nodepool.yaml) (`image-version: v1`, `terminationGracePeriod: 2m`, budget `nodes: "1"`) and [`web.yaml`](web.yaml) (6 replicas, one on each node, PDB `maxUnavailable: 1`). Create them:

   ```sh
   kubectl apply -f labs/08-drift-upgrade/
   kubectl get nodes -l karpenter-lab -L image-version
   ```

   You see 6 nodes with `v1`.

2. Protect one pod, as a stubborn app team does:

   ```sh
   kubectl -n lab annotate "$(kubectl -n lab get pod -l app=web -o name | head -1)" karpenter.sh/do-not-disrupt=true
   ```

3. Release the new image:

   ```sh
   kubectl patch nodepool general --type merge -p '{"spec":{"template":{"metadata":{"labels":{"image-version":"v2"}}}}}'
   ```

4. Watch `just watch`. All NodeClaims show `DRIFTED True` within seconds. Count the versions:

   ```sh
   watch -n 5 'kubectl get nodes -l karpenter-lab -L image-version --no-headers | awk "{print \$NF}" | sort | uniq -c'
   ```

   A shortened test run, one line every 15 seconds, with the count of running `web` pods:

   ```text
   12:31:27  5 v1  1 v2   web-running=6
   12:31:57  4 v1  3 v2   web-running=6
   12:32:28  2 v1  4 v2   web-running=6
   12:34:15  2 v1  4 v2   web-running=6
   12:34:31  1 v1  4 v2   web-running=5
   12:35:01        6 v2   web-running=6
   ```

   The 5 normal nodes rolled in about 90 seconds. The node with the protected pod waited about 2 minutes, then went.

5. Find the drift events:

   ```sh
   kubectl get events --field-selector involvedObject.kind=Node | grep -E 'Drifted|TerminationGracePeriod'
   ```

## Why

- Karpenter stores a hash of the NodePool template on each NodeClaim. A changed hash marks the NodeClaim `Drifted`. Changed requirements (lab 02) or a new image found by the NodeClass also cause drift.
- Drift is a graceful method. Karpenter starts the replacement first, waits until it is ready, then drains the old node. The budget `nodes: "1"` allows one node at a time.
- The PDB kept at least 5 of 6 `web` replicas up. The short dip to 5 is the drain of the protected node.
- Without `terminationGracePeriod`, the `do-not-disrupt` pod blocks drift of its node for ever. With it, Karpenter drifts the node anyway and deletes the pod when the grace period ends. A misconfigured app cannot block a security patch.
- Behavioral fields (`weight`, `limits`, `disruption`) do not cause drift.

## Check yourself

<details><summary>1. You change only `spec.disruption.budgets`. Do the nodes drift?</summary>

No. `disruption` is a behavioral field. It is not part of the NodeClaim template.
</details>

<details><summary>2. You have 300 nodes and a budget of 10%. How many nodes can drift at one time?</summary>

30. Use a smaller number, or a change window from lab 07, for a slower roll.
</details>

## On EKS

- Pin the AMI with `amiSelectorTerms` (for example `alias: al2023@v20241011`) and change it through Git to roll. With `@latest`, each new AMI release starts a drift.
- EKS Auto Mode marks every node as drifted after a control-plane upgrade, and when a new Auto Mode AMI comes out, about once a week. Lab 13 runs that upgrade.

Next: [lab 09](../09-expiry/README.md). Run `just reset` first.
