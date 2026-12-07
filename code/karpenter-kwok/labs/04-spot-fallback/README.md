# Lab 04: Spot first, on-demand as fallback

Time: 8 minutes. Level: intermediate. Track: FinOps.

## Scenario

Finance wants most stateless pods on spot capacity, about 30% cheaper. Operations wants a cap on the spot share, so a spot shortage cannot take all replicas at once. You build two NodePools: spot with a high weight and a CPU limit, and on-demand as the fallback.

## Predict

1. You start 20 pods of 1 CPU. The spot NodePool has `weight: 50` and `limits.cpu: "16"`. How many pods run on spot?
2. What does the bill look like, compared with all on-demand?

## Run

1. Read [`nodepools.yaml`](nodepools.yaml). Then create the two NodePools and the demand:

   ```sh
   kubectl apply -f labs/04-spot-fallback/nodepools.yaml
   kubectl -n lab scale deploy inflate --replicas=20
   ```

2. Wait about 40 seconds. Then look at the nodes and the bill:

   ```sh
   kubectl get nodeclaims -L karpenter.sh/capacity-type
   just cost
   ```

   ```text
   on-demand-n7wlc   on-demand   c-8x-amd64-linux    on-demand
   spot-bkh2n        spot        c-16x-amd64-linux   spot

   NODEPOOL   CAPACITY   NODES  PRICE/H
   on-demand  on-demand  1      0.217
   spot       spot       1      0.304
   TOTAL      -          2      0.521    (x730 = 380 per month)
   ```

   15 pods run on the spot node and 5 on the on-demand node.

3. Look at the weights and limits:

   ```sh
   kubectl get nodepools -o custom-columns=NAME:.metadata.name,WEIGHT:.spec.weight,LIMIT_CPU:.spec.limits.cpu
   ```

## Why

- Karpenter tries the NodePool with the highest weight first. The spot pool filled up to its limit of 16 CPUs: one 16-CPU node with room for 15 pods.
- A limit counts the capacity of the nodes, not the pod requests. When the next node would pass the limit, Karpenter goes to the NodePool with the next weight.
- The same 20 pods on on-demand only cost $0.651 an hour (`c-16x` $0.434 + `c-8x` $0.217). The mix saves 20%. All spot would cost $0.456.
- A limit is also a cost guardrail. A runaway deployment cannot buy more than the limit.

## Check yourself

<details><summary>1. What happens when you raise the spot limit to "64"?</summary>

New pods go to spot until the new limit. Existing on-demand nodes stay. Consolidation can move their pods to cheaper spot capacity later, when the spot pool has room. Try it: `kubectl patch nodepool spot --type merge -p '{"spec":{"limits":{"cpu":"64"}}}'`.
</details>

<details><summary>2. A single NodePool can allow both `spot` and `on-demand`. Which one does Karpenter pick?</summary>

Spot, when a spot offering fits, because it is cheaper. It falls back to on-demand when spot has no capacity. Two pools with weights give you an explicit share and a cap.
</details>

## On EKS

- Spot nodes get a 2-minute interruption notice. Karpenter reads it from an SQS queue (`--interruption-queue`), drains the node and starts a replacement. KWOK has no interruptions, so this lab cannot show it.
- Use many instance types in a spot NodePool. More spot pools give fewer interruptions.
- Reserved capacity (`karpenter.sh/capacity-type: reserved`) is a third value for capacity reservations.

Next: [lab 05](../05-consolidation/README.md). Run `just reset` first.
