# Karpenter on k3s with KWOK

Hands-on lessons for [Karpenter](https://karpenter.sh) v1.15.2, from the first node to an EKS Auto Mode game day. Karpenter runs with its KWOK cloud provider: it makes fake nodes with no kubelet. Every Karpenter decision is real, the nodes cost nothing, and a node "boots" in 10 seconds.

Plan 2 hours: 15 minutes of setup and 13 lessons of 8 to 10 minutes.

## How the lessons work

This folder is a `/teach` workspace. Each lesson is one HTML page in `lessons/`.

When the host has no browser, read the lessons on your laptop through VS Code:

1. Connect VS Code on the laptop to the host with Remote - SSH.
2. In a VS Code terminal, start a web server in this folder. Keep it open:

   ```sh
   python3 -m http.server 8000 --bind 127.0.0.1
   ```

   `--bind 127.0.0.1` keeps the files off the network.

3. Open the **Ports** tab next to the terminal. If port 8000 is not in the list, click **Forward a Port** and type `8000`.
4. On the laptop, open `http://localhost:8000/lessons/0001-first-node.html`. If the **Forwarded Address** column shows a different address, use that address.

Run the lesson commands in a second terminal on the host. Press Ctrl+C in the first terminal to stop the server.

Each lesson gives you one win, in this order:

1. **Recall**: questions on an earlier lesson. Answer from memory.
2. **Scenario**: the problem a team has.
3. **Predict**: pick an answer before you run anything.
4. **Run**: the commands, with the output of a test run.
5. **Why**: what Karpenter did, the rule behind it, and the sources.
6. **Check yourself**: questions with feedback at once.
7. **On EKS**: what changes on AWS.

Something is not clear? Run `/teach` in this folder and ask. The agent reads [`MISSION.md`](MISSION.md), [`NOTES.md`](NOTES.md) and [`learning-records/`](learning-records/) to choose the next step.

Read [How Karpenter works](docs/how-karpenter-works.md) first (10 minutes).

## The lessons

| Lesson | You learn |
|---|---|
| [01 First node](lessons/0001-first-node.html) | Pending pod to NodeClaim to node. Batching. |
| [02 Right-size](lessons/0002-right-size.html) | Instance choice from requests. Cost of narrow requirements. Custom labels. |
| [03 Placement](lessons/0003-placement.html) | Zones, arm64, why a pod stays Pending, and a zone list that blocks a spread. |
| [04 Spot fallback](lessons/0004-spot-fallback.html) | Weighted NodePools and limits as a cost guardrail. |
| [05 Consolidation](lessons/0005-consolidation.html) | `WhenEmpty` against `WhenEmptyOrUnderutilized`. |
| [06 Protect pods](lessons/0006-protect-pods.html) | PDBs and `karpenter.sh/do-not-disrupt`. |
| [07 Budgets](lessons/0007-budgets.html) | Disruption rate and change windows. |
| [08 Drift upgrade](lessons/0008-drift-upgrade.html) | Roll a node image, one node at a time. |
| [09 Expiry](lessons/0009-expiry.html) | Maximum node lifetime and `terminationGracePeriod`. |
| [10 Node repair](lessons/0010-node-repair.html) | Auto repair and its 20% safety rule. |
| [11 Headroom](lessons/0011-headroom.html) | Static NodePools and CapacityBuffers. |
| [12 FinOps](lessons/0012-finops.html) | NodeOverlay prices and cost metrics. |
| [13 Auto Mode](lessons/0013-auto-mode.html) | EKS Auto Mode on k3s and an upgrade game day. |

Keep the [glossary](reference/glossary.html) and the [cheat sheet](reference/cheatsheet.html) open. Both print well. [Karpenter on EKS](reference/eks-design.html) gives the install, the NodePool design and the zone rules for AWS.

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
5. Start [lesson 01](lessons/0001-first-node.html). Run `just reset` after each lesson.

`just --list` shows all recipes. `just down` removes everything, the registry too.

## Your other workloads

The lab shares the cluster with your workloads, and it changes nothing on the real node:

- Each fake node has the label and the taint `karpenter-lab`. Lab pods select them. Other pods stay off the fake nodes.
- A DaemonSet that tolerates every taint also runs a pod on each fake node, for example the Prometheus `node-exporter`. Prometheus then shows those targets as down. It has no effect on the lessons.
- KWOK manages only nodes with the label `kwok-partition=a`. Karpenter sets it on the fake nodes.

## The workspace

| Path | What it holds |
|---|---|
| `lessons/` | One HTML page for each lesson. |
| `reference/` | The glossary, the cheat sheet and the EKS design rules. |
| `assets/` | The shared stylesheet and the quiz component of all pages. |
| `labs/` | The manifests that the lessons apply. `labs/base/` holds the lab namespace, the KWOKNodeClass and `inflate`. |
| `MISSION.md` | Why you learn Karpenter, and what success looks like. |
| `RESOURCES.md` | The trusted sources and the communities. |
| `NOTES.md` | Your preferences for the lessons. |
| `learning-records/` | What you showed that you know. `/teach` adds a record when you show new knowledge. |

## The docs

- [How Karpenter works](docs/how-karpenter-works.md): the model and the flows.
- [From KWOK to EKS](docs/from-kwok-to-eks.md): what is the same on AWS, EKS Auto Mode, and what KWOK cannot show.
- [Resume notes](docs/resume.md): resume lines and interview questions.
- Research note: [docs/research/karpenter-kwok-k3s.md](../../docs/research/karpenter-kwok-k3s.md). The sources and the facts found in the source code.
