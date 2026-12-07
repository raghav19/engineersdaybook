# Lab 13: Capstone: EKS Auto Mode on k3s

Time: 10 minutes. Level: advanced. Track: DevOps and FinOps.

## Scenario

Your company plans to move to EKS Auto Mode. AWS then runs Karpenter for you, with two built-in NodePools that you cannot edit. Before the move, you copy that setup to k3s and run a game day: a control-plane upgrade from 1.37 to 1.38. In Auto Mode, AWS marks every node as drifted after a control-plane upgrade.

## Predict

1. 2 add-on pods and 10 shop pods, spread over 4 zones. How many nodes in each pool?
2. Both pools have a 10% budget. How many nodes roll at one time?
3. Does any shop pod go Pending during the upgrade?

## Run

1. Read [`nodepools.yaml`](nodepools.yaml) and [`workloads.yaml`](workloads.yaml). Compare each setting with the Auto Mode facts in [the EKS mapping](../../docs/from-kwok-to-eks.md#eks-auto-mode). Then create them:

   ```sh
   kubectl apply -f labs/13-auto-mode/
   ```

   After about 40 seconds, `just cost` shows:

   ```text
   NODEPOOL         CAPACITY   NODES  PRICE/H
   general-purpose  on-demand  4      0.434
   system           on-demand  2      0.054
   ```

   `system` has two `c-1x` nodes for the add-ons. `general-purpose` has one `c-4x` node in each zone.

2. Start the game day. Upgrade the "control plane":

   ```sh
   for p in system general-purpose; do
     kubectl patch nodepool "$p" --type merge -p '{"spec":{"template":{"metadata":{"labels":{"k8s-version":"1.38"}}}}}'
   done
   ```

3. Watch the roll and the shop:

   ```sh
   watch -n 5 'kubectl get nodes -l karpenter-lab -L karpenter.sh/nodepool,k8s-version; kubectl -n lab get pods -l app=shop --no-headers | grep -c Running'
   ```

   A shortened test run:

   ```text
   12:59:09  6 on 1.37  2 on 1.38   shop running 10, pending 0
   12:59:40  2 on 1.37  4 on 1.38   shop running 10, pending 0
   13:00:26             6 on 1.38   shop running 10, pending 0
   ```

   All 6 nodes rolled in about 90 seconds. No pod went Pending.

4. Write your game-day report. Answer the questions below.

## Why

- Each NodePool has its own budget. 10% of 4 nodes and 10% of 2 nodes both round up to 1. So each pool rolls 1 node at a time, and the two pools roll in parallel.
- Drift starts each replacement before the drain, and the shop PDB (`maxUnavailable: 20%`) allows 2 of 10 pods down. So no pod waits for a node.
- The `CriticalAddonsOnly` taint keeps app pods off the `system` pool. Add-ons tolerate the taint and select the pool.
- `expireAfter: 336h` and `terminationGracePeriod: 24h` are the Auto Mode defaults. Karpenter replaces every node within 15 days, even with no upgrade.

## Check yourself

<details><summary>1. In Auto Mode you cannot edit the built-in pools. How do you run spot or arm64?</summary>

Create your own NodePool with `nodeClassRef` to the Auto Mode `NodeClass` (group `eks.amazonaws.com`). Disable a built-in pool if you do not need it.
</details>

<details><summary>2. Which setting in this lab would you change for a 300-node production cluster, and why?</summary>

The budget. 10% of 300 is 30 nodes at one time. Add a change window for `Drifted`, or a smaller number, and check that the PDBs allow the drains.
</details>

<details><summary>3. Name one thing that Auto Mode does that this lab cannot show.</summary>

The real AMI roll, spot interruption handling, the node monitoring agent and the managed add-ons. See [the EKS mapping](../../docs/from-kwok-to-eks.md).
</details>

## On EKS

- With self-managed Karpenter, you own the controller upgrade, the CRDs, the IAM role and the interruption queue. With Auto Mode, AWS owns them, and you keep the NodePools and the budgets.

You finished all labs. Run `just reset`. Read [the resume notes](../../docs/resume.md) next.
