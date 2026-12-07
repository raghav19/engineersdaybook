# Lab 10: Node auto repair

Time: 8 minutes. Level: advanced. Track: DevOps.

## Scenario

At 03:00 a disk fails on one node. A node agent (the EKS node monitoring agent, or Node Problem Detector) sets a bad condition on the node. Nobody is awake. Karpenter replaces the node. Then a bad driver update breaks half the fleet at once. Karpenter must not replace every node in a panic.

## Predict

1. One of 6 nodes gets the condition `KWOKUnhealthy=True`. The KWOK repair policy tolerates it for 30 seconds. When does the node go?
2. Then 3 of 6 nodes break at the same time. What does Karpenter do?

## Run

1. Create the NodePool (2-CPU nodes) and `web` (6 replicas, one on each node):

   ```sh
   kubectl apply -f labs/10-node-repair/
   kubectl get nodes -l karpenter-lab
   ```

2. Break one node:

   ```sh
   N=$(kubectl get nodes -l karpenter-lab -o name | head -1 | cut -d/ -f2)
   just break "$N"
   ```

3. Wait about 40 seconds. Read the log and the events:

   ```sh
   kubectl -n kube-system logs deploy/karpenter --since=2m | jq -r 'select(.message|test("repair policy")) | "\(.message) \(.condition)"'
   kubectl get events -A | grep Unhealthy
   ```

   ```text
   matched repair policy KWOKUnhealthy
   selected repair policy KWOKUnhealthy
   DisruptionTerminating   Disrupting Node: Unhealthy
   Evicted                 Evicted pod: Unhealthy
   ```

   You have 6 healthy nodes again.

4. Break 3 nodes at the same time:

   ```sh
   for N in $(kubectl get nodes -l karpenter-lab -o name | head -3 | cut -d/ -f2); do just break "$N"; done
   ```

   After about 45 seconds:

   ```sh
   kubectl get events -A | grep NodeRepairBlocked
   ```

   ```text
   NodeRepairBlocked   more than 20% of nodes in nodepool "general" are unhealthy
   ```

5. Fix the root cause on 2 nodes:

   ```sh
   for N in $(kubectl get nodes -l kwok.x-k8s.io/stage=unhealthy -o name | head -2 | cut -d/ -f2); do just heal "$N"; done
   ```

   1 of 6 is now under the threshold. In about 40 seconds Karpenter repairs the last broken node.

## Why

- Repair needs the `NodeRepair` feature gate (alpha). This lab turns it on.
- The cloud provider defines the repair policies: a node condition, a toleration time and an action. KWOK replaces a node after `KWOKUnhealthy=True` for 30 seconds, or after `Ready=False` for 10 minutes. AWS uses `Ready`, plus agent conditions such as `KernelReady` and `StorageReady`.
- In v1.15, repair is a disruption method with the reason `Unhealthy`. It obeys the NodePool budget and starts a replacement when the pods need room.
- The safety rule: when more than 20% of a NodePool's nodes are unhealthy (rounded up), repair stops. 20% of 6 is 1.2, rounded up to 2. Two broken nodes are not "more than 2", so they get repaired. Three are.
- A node with the annotation `karpenter.sh/do-not-repair: "true"` is never repaired.
- `just break` adds the label `kwok.x-k8s.io/stage=unhealthy`. Without it, KWOK resets the conditions of the node.

## Check yourself

<details><summary>1. Why does a mass failure stop repair instead of speeding it up?</summary>

When many nodes fail at once, the cause is usually shared: a bad AMI, a network fault or an agent bug. Replacements would fail in the same way and drain the whole cluster.
</details>

<details><summary>2. Which object must exist on the node before Karpenter can repair it?</summary>

A node condition that matches a repair policy. Karpenter does not probe the node itself. An agent or the kubelet sets the condition.
</details>

## On EKS

- Run the EKS node monitoring agent. It sets the conditions that Karpenter reads. Auto Mode includes it.
- The public docs page for v1.15 still describes the older repair controller. The source in `pkg/controllers/disruption/repair.go` describes the budget-aware method that this lab shows.

Next: [lab 11](../11-headroom/README.md). Run `just reset` first.
