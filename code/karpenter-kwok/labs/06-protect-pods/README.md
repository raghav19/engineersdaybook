# Lab 06: Protect pods from consolidation

Time: 8 minutes. Level: intermediate. Track: DevOps.

## Scenario

Consolidation saves money, but the payments team runs one replica and cannot accept a restart in business hours. You learn the two controls that the app team owns: a PodDisruptionBudget (PDB) and the `karpenter.sh/do-not-disrupt` annotation.

## Predict

1. `payments` runs alone on a small node. A bigger node has room for it. What does Karpenter do when a PDB allows 0 evictions?
2. What changes when you replace the PDB with the annotation?

## Run

1. Read [`nodepool.yaml`](nodepool.yaml) (2-CPU and 4-CPU nodes, `consolidateAfter: 0s`) and [`payments.yaml`](payments.yaml). Fill one 4-CPU node:

   ```sh
   kubectl apply -f labs/06-protect-pods/nodepool.yaml
   kubectl -n lab scale deploy inflate --replicas=3
   ```

2. After about 25 seconds, start `payments` with its PDB:

   ```sh
   kubectl apply -f labs/06-protect-pods/payments.yaml
   kubectl get nodes -l karpenter-lab -L node.kubernetes.io/instance-type
   ```

   `payments` gets its own `c-2x` node, because the `c-4x` node is full.

3. Make room on the big node. Wait up to 2 minutes for the event:

   ```sh
   kubectl -n lab scale deploy inflate --replicas=2
   kubectl get events --field-selector involvedObject.kind=Node -w | grep -E 'Pdb|do-not-disrupt|Disrupting'
   ```

   ```text
   DisruptionBlocked   Pdb prevents pod evictions (PodDisruptionBudget=[lab/payments])
   ```

   Keep the `-w` command open.

4. In another terminal, swap the PDB for the annotation:

   ```sh
   kubectl -n lab annotate pod -l app=payments karpenter.sh/do-not-disrupt=true
   kubectl -n lab delete pdb payments
   ```

   In about 80 seconds you see:

   ```text
   DisruptionBlocked   Pod has "karpenter.sh/do-not-disrupt" annotation (Pod=lab/payments-...)
   ```

5. Remove the annotation:

   ```sh
   kubectl -n lab annotate pod -l app=payments karpenter.sh/do-not-disrupt-
   ```

   In about 80 seconds you see `Disrupting Node: Underutilized`. `payments` moves to the `c-4x` node and the `c-2x` node goes.

## Why

- Karpenter evicts pods with the Kubernetes Eviction API, so it obeys PDBs. A node with a pod that cannot be evicted is not a candidate.
- The annotation works like a PDB for one pod. A value such as `"30m"` protects the pod for 30 minutes after it starts.
- You can also put `karpenter.sh/do-not-disrupt: "true"` on a node. Then Karpenter does not disrupt that node voluntarily.
- These controls block the graceful methods: consolidation and drift. They do not block expiration, repair or interruption. Lab 09 shows how `terminationGracePeriod` puts an upper limit on the block.

## Check yourself

<details><summary>1. A PDB with `minAvailable: 100%` sits on a deployment in every namespace. What happens to the cost savings?</summary>

Consolidation cannot move those pods, so their nodes never consolidate. One strict PDB can pin a whole node.
</details>

<details><summary>2. When is the duration form of the annotation a better choice?</summary>

For a job with a known run time, for example a 20-minute report. It protects the run, then lets Karpenter pack the node.
</details>

## On EKS

- The behavior is the same. Audit PDBs before you turn on `WhenEmptyOrUnderutilized`. A PDB with `maxUnavailable: 0` blocks every drain.

Next: [lab 07](../07-budgets/README.md). Run `just reset` first.
