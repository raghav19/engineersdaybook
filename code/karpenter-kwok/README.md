# Karpenter on k3s with KWOK

Hands-on labs for [Karpenter](https://karpenter.sh) v1.15.2, from the first node to an EKS Auto Mode game day. Karpenter runs with its KWOK cloud provider: it makes fake nodes with no kubelet. Every Karpenter decision is real, the nodes cost nothing, and a node "boots" in 10 seconds.

Plan 2 hours: 15 minutes of setup and 13 labs of 8 to 10 minutes.

## How each lab works

Each lab is a real-world scenario in the same order:

1. **Scenario**: the problem a team has.
2. **Predict**: write your answers before you run anything.
3. **Run**: the commands, with the output of a test run.
4. **Why**: what Karpenter did, and the rule behind it.
5. **Check yourself**: questions with hidden answers.
6. **On EKS**: what changes on AWS.

Read [How Karpenter works](docs/how-karpenter-works.md) first (10 minutes).

## The labs

| Lab | You learn |
|---|---|
| [01 First node](labs/01-first-node/README.md) | Pending pod to NodeClaim to node. Batching. |
| [02 Right-size](labs/02-right-size/README.md) | Instance choice from requests. Cost of narrow requirements. |
| [03 Placement](labs/03-placement/README.md) | Zones, arm64, and why a pod stays Pending. |
| [04 Spot fallback](labs/04-spot-fallback/README.md) | Weighted NodePools and limits as a cost guardrail. |
| [05 Consolidation](labs/05-consolidation/README.md) | `WhenEmpty` against `WhenEmptyOrUnderutilized`. |
| [06 Protect pods](labs/06-protect-pods/README.md) | PDBs and `karpenter.sh/do-not-disrupt`. |
| [07 Budgets](labs/07-budgets/README.md) | Disruption rate and change windows. |
| [08 Drift upgrade](labs/08-drift-upgrade/README.md) | Roll a node image, one node at a time. |
| [09 Expiry](labs/09-expiry/README.md) | Maximum node lifetime and `terminationGracePeriod`. |
| [10 Node repair](labs/10-node-repair/README.md) | Auto repair and its 20% safety rule. |
| [11 Headroom](labs/11-headroom/README.md) | Static NodePools and CapacityBuffers. |
| [12 FinOps](labs/12-finops/README.md) | NodeOverlay prices and cost metrics. |
| [13 Auto Mode](labs/13-auto-mode/README.md) | EKS Auto Mode on k3s and an upgrade game day. |

## Set up the lab

You need a k3s cluster (tested on v1.37.2) and these tools on the host: `kubectl`, `helm` 4, `go`, `docker`, `just`, `jq`, `git` and `watch`. Port 5000 on `127.0.0.1` must be free.

Run every command in this folder.

1. Check that `kubectl` points at the k3s cluster:

   ```sh
   kubectl config current-context
   kubectl get nodes
   ```

2. Install the lab. The first run builds the image, so it needs about 3 minutes:

   ```sh
   just up
   ```

   `just up` starts a registry on `127.0.0.1:5000`, builds the Karpenter KWOK image, and installs KWOK and Karpenter in `kube-system`.

3. Check it:

   ```sh
   kubectl -n kube-system get deploy karpenter kwok-controller-a
   kubectl get kwoknodeclass default
   ```

   Both deployments show `1/1`.

4. Open a second terminal here and run `just watch`. Keep it open.
5. Start [lab 01](labs/01-first-node/README.md). Run `just reset` after each lab.

## Your other workloads

The lab shares the cluster with your workloads, and it changes nothing on the real node:

- Each fake node has the label and the taint `karpenter-lab`. Lab pods select them. Other pods stay off the fake nodes.
- A DaemonSet that tolerates every taint also runs a pod on each fake node, for example the Prometheus `node-exporter`. Prometheus then shows those targets as down. It has no effect on the labs.
- KWOK manages only nodes with the label `kwok-partition=a`. Karpenter sets it on the fake nodes.

## The recipes

- `just up`: install everything. `just down`: remove everything, the registry too.
- `just reset`: delete the lab objects and wait for the fake nodes to go.
- `just watch` and `just status`: NodePools, NodeClaims and lab pods.
- `just cost`: the list price of the lab nodes, by NodePool and capacity type.
- `just metrics <prefix>`: Karpenter metrics, for example `just metrics karpenter_nodepools`.
- `just break <node>` and `just heal <node>`: add or remove a fake node fault (lab 10).

## The docs

- [How Karpenter works](docs/how-karpenter-works.md): the model, the flows and the names.
- [From KWOK to EKS](docs/from-kwok-to-eks.md): what is the same on AWS, EKS Auto Mode, and what KWOK cannot show.
- [Resume notes](docs/resume.md): resume lines and interview questions.
- Research note: [docs/research/karpenter-kwok-k3s.md](../../docs/research/karpenter-kwok-k3s.md). The sources and the facts found in the source code.
