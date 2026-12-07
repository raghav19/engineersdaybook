# Lab 02: Right-size from the requests

Time: 8 minutes. Level: beginner. Track: FinOps.

## Scenario

A team adds an in-memory cache. It needs 24 GiB of memory and 1 CPU. A platform team that allows only compute-optimized nodes pays for many CPUs that nobody uses. You compare a flexible NodePool with a narrow one.

## Predict

1. One `inflate` pod asks for 1 CPU. Does it get a 1-CPU node?
2. The cache asks for 1 CPU and 24 GiB. Which family wins: `c` (2 GiB a CPU), `s` (4 GiB) or `m` (8 GiB)?
3. You then allow only the `c` family. What happens to the node that runs the cache?

## Run

1. Create the NodePool and one small pod:

   ```sh
   kubectl apply -f labs/02-right-size/nodepool.yaml
   kubectl -n lab scale deploy inflate --replicas=1
   ```

   In `just watch` you see a `c-2x-amd64-linux` node.

2. Read [`cache.yaml`](cache.yaml). Then create the cache:

   ```sh
   kubectl apply -f labs/02-right-size/cache.yaml
   just cost
   ```

   ```text
   NODEPOOL  CAPACITY   NODES  PRICE/H
   general   on-demand  2      0.189
   ```

   The cache node is `m-4x-amd64-linux` (4 CPUs, 32 GiB, $0.134 an hour).

3. Compare the two NodePool files:

   ```sh
   diff labs/02-right-size/nodepool.yaml labs/02-right-size/nodepool-c-only.yaml
   ```

4. Allow only the `c` family, and wait about 45 seconds:

   ```sh
   kubectl apply -f labs/02-right-size/nodepool-c-only.yaml
   kubectl get events --field-selector involvedObject.kind=Node | grep Disrupting
   just cost
   ```

   ```text
   Disrupting Node: Drifted
   NODEPOOL  CAPACITY   NODES  PRICE/H
   general   on-demand  2      0.489
   ```

   The cache now runs on `c-16x-amd64-linux` (16 CPUs, 32 GiB, $0.434 an hour).

## Why

- Karpenter sizes the node from the pod requests, not from usage. A wrong request gives a wrong node.
- Each node keeps some CPU and memory for the system. A 1-CPU node has less than 1 allocatable CPU, so a 1-CPU pod needs the 2-CPU type.
- The `m` family gives the most memory for each dollar. Karpenter picks the cheapest type that fits.
- With only `c`, the cheapest type with 24 GiB free is a 16-CPU node. You pay for 15 idle CPUs: 2.6 times the cost of the whole cluster before.
- The old `m-4x` node no longer matched the NodePool requirements. Karpenter marked it `Drifted` and replaced it. Lab 08 covers drift.

## Check yourself

<details><summary>1. A developer sets requests to 4 CPUs "to be safe" on a pod that uses 0.2. What is the effect on the bill?</summary>

Karpenter buys nodes for 4 CPUs a pod. Right-size the requests first. Use the VPA or real usage data.
</details>

<details><summary>2. Why do FinOps teams ask for wide NodePool requirements?</summary>

More instance types give Karpenter more chances to find a cheap fit, and more spot pools to choose from.
</details>

## On EKS

- The family label is `karpenter.k8s.aws/instance-family`. Other useful labels: `instance-category`, `instance-generation`, `instance-cpu`.
- A good default allows many families and sizes, and excludes only what the workload cannot use.

Next: [lab 03](../03-placement/README.md). Run `just reset` first.
