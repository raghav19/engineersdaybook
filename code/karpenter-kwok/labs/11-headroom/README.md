# Lab 11: Fixed capacity and warm headroom

Time: 10 minutes. Level: advanced. Track: DevOps and FinOps.

## Scenario

Two teams want capacity before the demand comes:

- The ingress team wants exactly 3 nodes at all times, as with a classic node group.
- The shop team runs a flash sale. New pods must start in seconds, not after a node boot.

You use a static NodePool for the first team and a CapacityBuffer for the second. Both features are alpha.

## Predict

1. The static NodePool has `replicas: 3` and `limits.nodes: 5`. You scale it to 8. How many nodes do you get?
2. A CapacityBuffer keeps room for 3 `inflate` pods. You then scale `inflate` from 0 to 3. Do the pods wait for a node?

## Run

Part A, the static NodePool:

1. Read [`static-pool.yaml`](static-pool.yaml). Create it:

   ```sh
   kubectl apply -f labs/11-headroom/static-pool.yaml
   kubectl get nodepool ingress
   ```

   You get 3 `c-4x` nodes with no pods on them.

2. Scale it like a deployment:

   ```sh
   kubectl scale nodepool ingress --replicas=5
   kubectl scale nodepool ingress --replicas=8
   kubectl get nodepool ingress
   ```

   You see `NODES 5`. The node limit caps the scale.

3. Scale it down and remove it:

   ```sh
   kubectl scale nodepool ingress --replicas=2
   kubectl delete nodepool ingress
   ```

Part B, the CapacityBuffer:

4. Read [`buffer.yaml`](buffer.yaml). Create a normal NodePool and the buffer:

   ```sh
   kubectl apply -f labs/11-headroom/nodepool.yaml -f labs/11-headroom/buffer.yaml
   kubectl -n lab get capacitybuffer inflate-headroom -o jsonpath='{.status.conditions[*].message}'; echo
   ```

   After about 30 seconds you see one `c-4x` node with no real pods, and:

   ```text
   Pod template resolved successfully All 3 virtual pods fit on existing capacity
   ```

5. Start the flash sale:

   ```sh
   kubectl -n lab scale deploy inflate --replicas=3; sleep 4; kubectl -n lab get pods
   ```

   All 3 pods are `Running` after 4 seconds. Without the buffer they were `Pending` for about 10 seconds. About 30 seconds later, `just watch` shows a second node: Karpenter refilled the buffer.

## Why

- A static NodePool keeps a node count. Consolidation does not touch it. Its limits accept only `limits.nodes`, and you cannot set `weight`. Once set, `replicas` cannot be removed.
- A CapacityBuffer adds virtual pods to Karpenter's simulation. They never exist as real pods. The nodes that hold them are not empty, so empty consolidation skips them. The events say `Node ... has buffer pods`.
- When real pods take the room, the virtual pods no longer fit, and Karpenter buys a node for them. You pay for the headroom all the time. That is the FinOps trade-off: speed against idle cost.
- The KWOK node boots in 10 seconds (`nodeRegistrationDelay` in [`../base/10-nodeclass.yaml`](../base/10-nodeclass.yaml)). On EC2 a node takes 30 to 60 seconds, so a buffer saves more time there.

## Check yourself

<details><summary>1. How did teams get headroom before CapacityBuffer?</summary>

With low-priority "pause" pods that hold room. Real pods preempt them, and Karpenter makes a node for the evicted pause pods.
</details>

<details><summary>2. When is a static NodePool the right tool?</summary>

When the node count is a contract: a licensed product per node, a fixed ingress fleet, or a migration from a node group.
</details>

## On EKS

- The API is `autoscaling.x-k8s.io/v1beta1` in Karpenter v1.15.2. The docs page still shows `v1alpha1`. The same API works with the Cluster Autoscaler.
- A buffer can also follow a workload with `scalableRef` and `percentage`, for example 20% of a deployment.

Next: [lab 12](../12-finops/README.md). Run `just reset` first.
