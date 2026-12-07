# Lab 03: Zones, architecture and a pod that cannot fit

Time: 8 minutes. Level: beginner. Track: DevOps.

## Scenario

The web team wants one replica in each zone, so a zone outage takes only one replica. A data team builds a batch job for arm64 only. A third team copies a manifest from another cloud, and its pod never starts. You find out why.

## Predict

1. `web` has 4 replicas, a zone spread with `maxSkew: 1`, and 4 zones. How many nodes do you get?
2. Two `arm-batch` pods ask for 2 CPUs each and `kubernetes.io/arch: arm64`. Which node size do you get?
3. Where does the error for the `lost` pod show?

## Run

1. Create the NodePool and `web`:

   ```sh
   kubectl apply -f labs/03-placement/nodepool.yaml -f labs/03-placement/web.yaml
   kubectl get nodes -l karpenter-lab -L node.kubernetes.io/instance-type,topology.kubernetes.io/zone
   ```

   You see 4 `c-2x-amd64-linux` nodes, one in each of `test-zone-a` to `test-zone-d`.

2. Create the other two workloads:

   ```sh
   kubectl apply -f labs/03-placement/arm-batch.yaml -f labs/03-placement/lost.yaml
   kubectl get nodes -l kubernetes.io/arch=arm64 -L node.kubernetes.io/instance-type
   ```

   You see one `c-8x-arm64-linux` node.

3. Look at the `lost` pod:

   ```sh
   kubectl -n lab get pods -l app=lost
   kubectl -n lab events --for "$(kubectl -n lab get pod -l app=lost -o name)"
   ```

   The pod stays `Pending`. Karpenter adds this event:

   ```text
   Failed to schedule pod, no instance type met the scheduling requirements or had enough resources
   or had a required offering, requirements=... topology.kubernetes.io/zone In [eu-west-1a], ...
   ```

## Why

- Karpenter runs the same scheduling rules as the kube-scheduler: node selectors, affinity, topology spread and tolerations. It adds the requirements of the pod to the requirements of the NodePool.
- To spread over 4 zones, Karpenter must make one node in each zone. Spread has a price: each zone needs its own node, even when one node can hold all replicas.
- The NodePool allows `amd64` and `arm64`. The pod selected arm64, so Karpenter made an arm64 node. Two 2-CPU pods do not fit in 3.9 allocatable CPUs, so the node is the 8-CPU type.
- No NodePool offers `eu-west-1a`. Karpenter writes the reason on the pod as an event and in its log. Read the `requirements=` list and look for the value that no NodePool allows.

## Check yourself

<details><summary>1. A pod is Pending and Karpenter makes no NodeClaim. Name three places to look.</summary>

The pod events, the Karpenter log (`could not schedule pod`), and the NodePool requirements, taints and limits.
</details>

<details><summary>2. Why does a `ScheduleAnyway` spread give fewer nodes than `DoNotSchedule`?</summary>

`ScheduleAnyway` is a preference. With the default `preferencePolicy: Respect`, Karpenter first tries it and then relaxes it when the pods cannot fit. `DoNotSchedule` is a hard rule.
</details>

## On EKS

- The zones are real (`us-east-1a` and others), and Karpenter can use only the zones of the subnets in the `EC2NodeClass`.
- Graviton (arm64) types cost less than x86 types of the same size. In KWOK the prices are equal. Lab 12 adds a discount with a NodeOverlay.

Next: [lab 04](../04-spot-fallback/README.md). Run `just reset` first.
