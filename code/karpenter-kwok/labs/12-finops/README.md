# Lab 12: FinOps: real prices and cost metrics

Time: 8 minutes. Level: advanced. Track: FinOps.

## Scenario

Your company signs a contract that gives 20% off arm64 nodes, as a Savings Plan or a Graviton discount does. Karpenter still sees the list price, so it keeps buying amd64. You tell Karpenter the real price, and you watch the cost in its metrics.

## Predict

1. amd64 and arm64 have the same list price here. Which architecture does Karpenter pick for 12 pods?
2. You apply a 20% discount for arm64. What happens to the running amd64 node?

## Run

1. Create a NodePool that allows both architectures, and 12 pods:

   ```sh
   kubectl apply -f labs/12-finops/nodepool.yaml
   kubectl -n lab scale deploy inflate --replicas=12
   ```

   After about 30 seconds:

   ```sh
   kubectl get nodes -l karpenter-lab -L node.kubernetes.io/instance-type,kubernetes.io/arch
   just metrics 'karpenter_(nodepools_cost_total|cluster_utilization_percent)'
   ```

   ```text
   c-16x-amd64-linux   amd64
   karpenter_cluster_utilization_percent{resource_type="cpu"} 46.08
   karpenter_nodepools_cost_total{nodepool="general"} 0.434
   ```

2. Read [`overlay.yaml`](overlay.yaml). Apply the discount and watch for about 60 seconds:

   ```sh
   kubectl apply -f labs/12-finops/overlay.yaml
   kubectl get nodeoverlay arm64-discount
   watch -n 10 'kubectl get nodes -l karpenter-lab -L kubernetes.io/arch'
   ```

   An arm64 node starts. Then the amd64 node goes. The events show `Consolidation candidate: replace` and `Disrupting Node: Underutilized`.

3. Wait until only the arm64 node is left. While both nodes exist, the metric shows their sum (0.78). Then compare the two views of cost:

   ```sh
   just metrics karpenter_nodepools_cost_total
   just cost
   ```

   ```text
   karpenter_nodepools_cost_total{nodepool="general"} 0.347
   TOTAL  -  1  0.434
   ```

## Why

- A NodeOverlay changes the instance data in Karpenter's simulation. `price` sets an absolute price. `priceAdjustment` changes it by a value or a percentage. `capacity` adds extended resources.
- The new price changed the result of consolidation. The same pods now fit on a cheaper node, so Karpenter replaced the amd64 node with no other change.
- `karpenter_nodepools_cost_total` includes the overlays. `just cost` reads the node label `eks-node-viewer/instance-price`, which is the list price at launch. Know which number your dashboard shows.
- `karpenter_cluster_utilization_percent` counts pod requests against allocatable capacity on all nodes, the real k3s node included.
- Useful metrics for a FinOps dashboard: `karpenter_nodepools_cost_total`, `karpenter_nodepools_usage`, `karpenter_nodepools_limit`, `karpenter_cluster_utilization_percent` and `karpenter_nodeclaims_disrupted_total`.

## Check yourself

<details><summary>1. Your company has Reserved Instances for the `m` family. How do you make Karpenter prefer it?</summary>

A NodeOverlay with `requirements` on the `m` family and a low `price` or a negative `priceAdjustment`. Another way is a weighted NodePool for that family with a CPU limit equal to the reservation.
</details>

<details><summary>2. Is `karpenter_nodepools_cost_total` your bill?</summary>

No. It is Karpenter's estimate for its decisions. The docs say that it is not an authoritative source for billing. Use the cloud bill and a cost tool for chargeback.
</details>

## On EKS

- Karpenter reads on-demand prices from the AWS Pricing API and spot prices from EC2. Overlays sit on top.
- The `karpenter_cloudprovider_instance_type_offering_price_estimate` metric exists on AWS. The KWOK build does not export it.
- Tag nodes per team (`spec.template.metadata.labels` and the `EC2NodeClass` tags) so your cost tool can split the bill.

Next: [lab 13](../13-auto-mode/README.md). Run `just reset` first.
