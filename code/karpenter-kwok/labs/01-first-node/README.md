# Lab 01: The first node

Time: 8 minutes. Level: beginner. Track: DevOps.

## Scenario

Your team deploys a new service. The cluster has no free room for it. With a node group autoscaler, you wait for a fixed group to grow by one node of a fixed size. Karpenter reads the pending pods and buys one node that fits all of them.

## Predict

Write your answers before you run the commands.

1. You start 5 pods. Each pod asks for 1 CPU and 1 GiB. How many nodes does Karpenter make?
2. Which instance type does it pick? Look at the price table in [the instance types](../../docs/how-karpenter-works.md#the-names).

## Run

1. Open a second terminal in `code/karpenter-kwok` and run `just watch`. Keep it open for all labs.
2. Read [`nodepool.yaml`](nodepool.yaml). Then create the NodePool:

   ```sh
   kubectl apply -f labs/01-first-node/
   kubectl get nodepool general
   ```

   You see `READY True` and `NODES 0`. A NodePool costs nothing until a pod needs a node.

3. Make demand:

   ```sh
   kubectl -n lab scale deploy inflate --replicas=5
   ```

4. Look at a pod while it waits:

   ```sh
   kubectl -n lab events --for "$(kubectl -n lab get pod -o name | head -1)"
   ```

   You see this order:

   ```text
   Warning   FailedScheduling   0/1 nodes are available: 1 node(s) didn't match Pod's node affinity/selector.
   Normal    Nominated          Pod should schedule on: nodeclaim/general-jfr8b
   Warning   FailedScheduling   ... 1 node(s) had untolerated taint(s).
   Normal    Scheduled          Successfully assigned lab/inflate-... to kwok-general-jfr8b-...
   ```

5. Read the decision in the Karpenter log:

   ```sh
   kubectl -n kube-system logs deploy/karpenter --since=5m | jq -r 'select(.message|test("provisionable|computed new|launched|registered|initialized")) | "\(.message) \(.NodeClaim.name // "") \(.["instance-type"] // "")"'
   ```

   ```text
   found provisionable pod(s)
   computed new nodeclaim(s) to fit pod(s)
   launched nodeclaim general-jfr8b c-8x-amd64-linux
   registered nodeclaim general-jfr8b
   initialized nodeclaim general-jfr8b
   ```

6. Read the conditions of the NodeClaim:

   ```sh
   kubectl get nodeclaims -o json | jq -r '.items[0].status.conditions[] | "\(.type)=\(.status)"'
   ```

   You see `Launched`, `Registered`, `Initialized` and `Ready`, all `True`.

7. Remove the demand and wait 30 to 60 seconds:

   ```sh
   kubectl -n lab scale deploy inflate --replicas=0
   kubectl get events --field-selector involvedObject.kind=Node | grep Disrupting
   ```

   You see `Disrupting Node: Empty`. The node goes.

## Why

- Karpenter watches for pods that the kube-scheduler marks unschedulable. It collects them for a short batch window (`batchIdleDuration` 1s, `batchMaxDuration` 10s), then simulates the scheduling.
- It makes one NodeClaim for all 5 pods: `c-8x-amd64-linux` (8 CPUs, $0.217 an hour). A 4-CPU node has 3.9 allocatable CPUs, so 5 pods do not fit. The 8-CPU `c` type is the cheapest node that fits.
- The NodeClaim is Karpenter's request for one machine. The cloud provider (here KWOK) makes the machine. The node joins the cluster with the taint `karpenter.sh/unregistered`. Karpenter removes it at registration. That is the second `FailedScheduling` event.
- The empty node goes because the NodePool has `consolidationPolicy: WhenEmptyOrUnderutilized` and `consolidateAfter: 30s`.

## Check yourself

<details><summary>1. Why did Karpenter not make 5 small nodes, one for each pod?</summary>

It bin-packs the batch into the cheapest set of nodes. One `c-8x` at $0.217 costs less than five `c-2x` at $0.054 each ($0.27).
</details>

<details><summary>2. What stops Karpenter from buying nodes without end?</summary>

`spec.limits.cpu: "64"` on the NodePool. Lab 04 uses limits.
</details>

## On EKS

- The NodeClass is an `EC2NodeClass`. It names the AMI, the subnets, the security groups and the IAM role.
- The node takes about 30 to 60 seconds to boot, not 10. Karpenter calls EC2 `CreateFleet`.
- The flow is the same: pending pod, NodeClaim, instance, node, pod bound.

Next: [lab 02](../02-right-size/README.md). Run `just reset` first.
