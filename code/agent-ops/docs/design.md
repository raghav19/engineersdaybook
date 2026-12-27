# Design of agent-ops

A GitOps platform on k3s, and an agent that proposes a fix PR when a Flux change breaks the cluster.

## The problem

- With GitOps, a merge to `main` is a deploy. Flux applies the new commit to the cluster within about one minute.
- CI checks only what it sees without a cluster. Here, CI checks the schemas of the manifests with `just check`. It does not render a Helm chart and it sends no traffic.
- Three levels of check exist. A fault can pass the first two and still break the cluster.
  - **Schema.** CI checks that each manifest is valid. This catches a wrong field or kind.
  - **Render and apply.** `helm template` renders a chart with its values, and Flux applies the result. This catches a chart that rejects its values. CI does not run it.
  - **Traffic.** Only live requests show if the app works. This catches a valid change that does the wrong thing, such as a wrong `targetPort`.
- So two kinds of fault pass CI and break the cluster:
  1. **Apply-time fault.** A chart bump with values that the new chart rejects. The Helm upgrade fails.
  2. **Run-time fault.** A change that each object accepts but that stops requests. All objects stay Ready.
- Today a human finds the cause. The human reads the Flux status, the events, the logs and the metrics, and compares chart versions. Then the human writes the fix. The cluster stays broken during all this time.
- An agent with write access to the cluster would be faster. But its change goes around Git and the review, and the cluster drifts from Git. An LLM that reads untrusted text (logs, alerts) would also hold write access.

## The solution approach

The agent proposes the fix. A human approves it. Git stays the only path for a change to the cluster.

```mermaid
flowchart LR
  D[Detect] --> G[Diagnose] --> C[Check] --> P[Propose]
  P --> A[Approve: human merges] --> F[Report]
```

1. **Detect.** Two triggers start the agent. A Flux error event reports an apply-time fault. A Prometheus alert reports a run-time fault.
2. **Diagnose.** An LLM loop reads the cluster through a read-only MCP server. It returns the cause, the evidence and the edits.
3. **Check.** Fixed code applies the edits to a clone of the repo. Then it runs `kustomize build`, `flux-schema validate` and `helm template`. The `helm template` run is the render that CI does not do.
4. **Propose.** The agent opens a fix PR and posts the cause and the PR link to Slack.
5. **Approve.** A human reviews the fix PR and merges it. The merge is the approval.
6. **Report.** The agent waits until Flux applies the merge commit. Then it checks the health and posts the result to Slack.

Each incident is one durable thread. Its checkpoints stay in Postgres, so a restart of the agent does not lose a wait.

The agent does not write to the cluster, does not merge a PR, does not roll back and does not change CI.

### The two scenarios

1. **Chart bump fails (apply-time fault).** Renovate bumps cert-manager to 1.21. CI passes. The Helm upgrade fails, because 1.21 has no `prometheus.servicemonitor.targetPort` and the values schema rejects the key. The fix PR deletes the key.
2. **Green but broken (run-time fault).** A commit sets a wrong `targetPort` on the Bookinfo `productpage` Service. Flux and all pods stay Ready, but requests fail. Traefik answers 5xx and the alert fires. The fix PR restores the port.
3. **One commit, two failures (grouping).** One commit breaks two objects. The agent starts one thread and opens one fix PR with two edits.

## The picture

![The platform of agent-ops: inside the k3s cluster, Flux applies Git and sends error events to the agent](diagrams/agent-ops.svg)

Source: [`diagrams/agent-ops.drawio`](diagrams/agent-ops.drawio).

## The cast

On the host:

- **k3s**: one node. It includes Traefik, ServiceLB, local-path storage and the Gateway API CRDs.
- **`just clusters/k3s/up`**: installs the Flux Operator, writes the Secret `agent-ops` and applies the FluxInstance.

On GitHub:

- **`main`**: the desired state of the cluster. A branch rule protects it.
- **CI `checks`**: runs the prek hooks of `prek.toml` on each PR. For agent-ops, the hook `flux-schema-check` runs `just check`.
- **Renovate**: opens the PR that bumps the cert-manager chart.

In the cluster:

- **Flux** (`flux-system`): four controllers.
  - **source-controller** reads Git and the OCI chart repositories.
  - **kustomize-controller** applies the 9 folders of `platform/` in the order of `dependsOn`.
  - **helm-controller** installs the 5 HelmReleases: cert-manager, the CloudNativePG operator, kube-prometheus-stack, the k6 Operator and the MCP server.
  - **notification-controller** sends the error events to the agent.
- **Traefik** (`kube-system`): the ingress of k3s. Flux applies its config from Git. It counts the 5xx responses, because no request reaches a pod with a wrong `targetPort`.
- **Prometheus, Alertmanager and Grafana** (`monitoring`): the metrics, the alert routing and the dashboards. The chart kube-prometheus-stack installs them with the Prometheus Operator.
- **Bookinfo** (`bookinfo`): the demo app. `productpage` calls `details` and `reviews`, and `reviews` calls `ratings`. A k6 load test sends one request each second through Traefik.
- **k6 Operator** (`k6-operator`): runs the load test of Bookinfo from a `TestRun` object.
- **cert-manager** (`cert-manager`): the chart that scenario 1 breaks.
- **CloudNativePG operator** (`cnpg-system`): runs the database from a `Cluster` object. It makes the Secret with the database password.
- **agent-ops-db** (`agent-ops`): the Postgres database of the checkpoints. A CloudNativePG `Cluster` with one instance and a local-path volume.
- **kubernetes-mcp-server** (`agent-ops`): the read-only view of the cluster and of Prometheus.
- **agent-ops** (`agent-ops`): one pod with four parts.
  - **Collector**: groups the triggers.
  - **Queue**: limits the parallel diagnoses.
  - **Graph**: the LangGraph flow of one incident.
  - **Resumer**: a loop that wakes the paused threads.

Outside the cluster:

- **Claude API**: the LLM of the diagnosis.
- **GitHub API**: the agent opens the fix PR and reads its state.
- **Slack incoming webhook**: the agent posts the cause, the PR link and the result.

## The flow in phases

### Once: the platform starts

```mermaid
flowchart LR
  A[Install k3s] --> B[just clusters/k3s/up]
  B --> C[Flux Operator and FluxInstance]
  C --> D[GitRepository on main]
  D --> E[9 Kustomizations apply the platform in order]
```

The host installs k3s and runs `up` once. After that, Flux does the work. It reads `main` every minute and applies each folder of `platform/`. The order is in `platform/sync.yaml`. cert-manager has no dependency on purpose, so its failure in scenario 1 stops no other folder.

### Each incident: the trigger

**Flow A: an apply-time fault (Flux trigger, scenario 1).**

```mermaid
sequenceDiagram
  participant H as Human
  participant G as GitHub
  participant F as Flux
  participant A as agent-ops
  participant M as MCP server
  participant S as Slack
  H->>G: merge Renovate PR (cert-manager bump)
  F->>G: pull main
  F->>F: helm upgrade fails
  F->>A: error event (POST /flux)
  A->>M: read HelmRelease, events, pods
  Note over A: diagnose uses Claude, then check fix
  A->>G: open fix PR
  A->>S: cause and PR link
  H->>G: review and merge fix PR
  A->>G: poll: merged
  F->>G: pull main
  F->>F: helm upgrade works
  A->>M: HelmRelease Ready?
  A->>S: fixed
```

Flux reports the fault and the agent reads the cause. A human merges the fix PR. Flux applies the merge commit, and the agent checks the result.

**Flow B: a run-time fault (Alertmanager trigger, scenario 2).**

```mermaid
sequenceDiagram
  participant H as Human
  participant G as GitHub
  participant F as Flux
  participant P as Prometheus and Alertmanager
  participant A as agent-ops
  participant M as MCP server
  participant S as Slack
  H->>G: merge commit with wrong targetPort
  F->>G: pull main
  F->>F: apply works, all objects Ready
  P->>P: scrapes Traefik, 5xx rule holds, alert fires
  P->>A: alert webhook (POST /alertmanager)
  A->>M: read Service, Endpoints, 5xx metrics
  Note over A: diagnose uses Claude, then check fix
  A->>G: open fix PR
  A->>S: cause and PR link
  H->>G: review and merge fix PR
  A->>G: poll: merged
  F->>G: pull main
  A->>M: 5xx rate back to normal?
  A->>S: fixed
```

Flux reports nothing here, because the apply works. Only the alert shows the fault. The alert reads the 5xx counter of Traefik, because no request reaches the pod. The rest of the flow is the same as flow A.

**What each trigger sends.**

- **Flux.** A `generic` Provider sends to `http://agent-ops.agent-ops.svc:8080/flux`. An Alert sends only the `error` events of HelmReleases and Kustomizations.
- **Alertmanager.** The receiver `agent` sends the standard webhook to `http://agent-ops.agent-ops.svc:8080/alertmanager`. The agent reads `groupKey`, `startsAt`, `labels` and `annotations.summary` of each alert.

### Each incident: the collector and the queue

```mermaid
flowchart LR
  F[Flux error events: one per object] --> C[Collector: wait, then group]
  A[Alertmanager webhook: one per group] --> C
  C -->|one group = one thread| Q[Queue: at most 3 diagnoses at once]
  Q --> G[Graph: intake, diagnose, and the rest]
```

One group is one incident. It gets one thread and one fix PR. The `diagnose` step reads all failing objects of the group and returns one set of edits.

- **Alertmanager** groups the alerts. `group_by` is `[alertname, namespace]` in the value `alertmanager.config` of the HelmRelease `kube-prometheus-stack`. The thread id is `groupKey@startsAt`, with the earliest `startsAt` of the group.
- **Flux** sends one event for each object. The collector waits 60 s, then groups the events by the Git commit that Flux applied. The thread id is that Git revision. A Kustomization event carries the revision in the metadata key `kustomize.toolkit.fluxcd.io/revision`. For a HelmRelease event, the collector reads the commit from the Kustomization that owns the release.
- **A known thread id** is a duplicate, and the agent drops it. A Flux event that arrives after the PR is open is a duplicate. `check_health` reports the object after the merge if it still fails.
- **A restart** loses the triggers that did not yet start a thread. Flux retries a failed release, and Alertmanager repeats after `repeat_interval`, so the triggers return.

### Each incident: the graph

```mermaid
flowchart TD
  T([Trigger arrives]) --> I[intake]
  I -->|known thread id| X([End: duplicate, no post])
  I -->|new thread id| D{{diagnose}}
  D --> C[check_fix]
  C -->|check fails| R[report to Slack]
  C -->|check passes| O[open_pr and post to Slack]
  O --> W([wait_merge: paused])
  W -->|PR closed| R
  W -->|PR merged| WR([wait_reconcile: paused])
  WR -->|15 min, not applied| R
  WR -->|Flux applied the commit| H[check_health]
  H --> R
  R --> E([End])
```

A hexagon is an LLM step. A rectangle is fixed code. A rounded box is a start, a pause or an end. All nodes share one state: the event, the thread id, the cause, the evidence, the edits, the PR URL and the result.

1. **`intake`** (code). Looks for the thread id in Postgres. A known id ends the run.
2. **`diagnose`** (Claude, at most 25 tool calls). Reads the failing objects through the MCP server. Returns the cause, the evidence and the edits.
3. **`check_fix`** (code). Applies the edits to a clone of the repo. Runs `kustomize build`, `flux-schema validate` and `helm template`. A failed check goes to `report` with "no safe fix".
4. **`open_pr`** (code). Pushes the branch `agent-ops/<thread id>` and opens the PR. Posts the cause and the PR link to Slack. A retry does not open a second PR, because the branch name is the same.
5. **`wait_merge`** (pause). Saves a checkpoint in Postgres and stops. A closed PR goes to `report`.
6. **`wait_reconcile`** (pause). Waits until Flux shows the merge commit as applied. After 15 min, it goes to `report` with "not applied".
7. **`check_health`** (code). Reads through MCP: the HelmRelease or Kustomization is Ready, the pods are Ready, and for scenario 2 the 5xx rate is normal.
8. **`report`** (code). Posts "fixed" or "still broken" to Slack.

### Each incident: the wait

```mermaid
sequenceDiagram
  participant P as Postgres
  participant R as Resumer loop
  participant G as GitHub
  participant M as MCP server
  participant W as Graph run
  participant S as Slack
  Note over P: N threads paused. Each is rows in a table. No process waits.
  loop every 60 s
    R->>P: list paused threads
    R->>G: one call: list the fix PRs
    R->>M: one call: list the Flux objects
    R->>W: resume each thread whose condition is true
  end
  W->>P: load the state of the thread
  W->>M: check health
  W->>S: report
  W->>P: save the final state
```

A paused thread holds no process, no memory and no Claude call. It is rows in Postgres. One resumer loop wakes the threads. The loop only reads and decides. The graph run writes the new checkpoint. After the human merges, everything is automatic.

### While the system runs

- **A restart.** At start, the agent reads the unfinished threads from Postgres. The resumer continues for each of them.
- **The cost of waiting.** The resumer makes 1 GitHub call and 1 MCP call for each tick, for any number of threads.
- **The cap.** At most 3 `diagnose` runs go at once. The rest wait in the queue. The cap protects the Claude rate limit.
- **One replica.** The resumer has no leader election. A second replica would resume a thread twice.

## Lifetimes

- **A thread**: from the trigger to the report. Its checkpoints stay in Postgres. Nothing deletes them.
- **The wait for the merge**: no time limit. A closed PR ends it.
- **The wait for the reconcile**: 15 min. Then the agent reports "not applied".
- **The collector window**: 60 s for a Flux group.
- **The Secret `agent-ops`**: until the next `up` or `down`. Nothing rotates the tokens.
- **The Secret `agent-ops-db-app`**: the operator makes it with the `Cluster`. It lives until `down` removes the `Cluster`. A rerun of `up` does not touch it.
- **The database**: a local-path volume, until `down` deletes the namespace `agent-ops`.

## Why the design looks like this

- **The graph is fixed. Only `diagnose` uses an LLM.** The LLM decides only the steps that need judgment. Fixed code runs each side effect. [ADR 0001](adr/0001-the-outer-flow-is-a-fixed-graph-with-one-llm-step.md)
- **The agent reads the cluster through a read-only MCP server only.** The agent has no Kubernetes RBAC. It reads untrusted text (logs, events, alerts), so its worst result is a bad fix PR. The check fix and the review stop it before the cluster. [ADR 0002](adr/0002-the-read-only-mcp-server-is-the-only-cluster-access.md)
- **The merge of the fix PR is the approval.** The agent has no merge call. The owner merges. The waits are polls, because the demo has no public URL. [ADR 0003](adr/0003-the-merge-of-the-fix-pr-is-the-approval.md)
- **The checkpoints stay in Postgres.** The CloudNativePG operator runs it. A move to a remote database changes only a Secret. [ADR 0004](adr/0004-checkpoints-in-postgres.md)
- **Flux syncs from Git.** A merge reaches the cluster with no publish step. [ADR 0005](adr/0005-flux-syncs-from-git.md)
- **One incident is one thread, and a cap limits the diagnoses.** One cause then gives one fix PR. [ADR 0006](adr/0006-one-incident-one-thread-and-a-cap.md)
- **The demo app is Bookinfo, and the 5xx metric comes from Traefik.** The platform needs no mesh. [ADR 0007](adr/0007-a-small-app-and-the-traefik-metric-replace-the-mesh.md)
- **The repo is public.** A fix PR shows evidence from logs and events. Run the demo only on a cluster with no sensitive data.
- **The tokens go from the host into a Secret, and the operator makes the database password.** `just clusters/k3s/up` makes the Secret `agent-ops`. The operator makes the Secret `agent-ops-db-app` in the cluster. No file and no commit holds them.

## The names

- **incident**: one broken state that one group of triggers reports.
- **trigger**: a Flux error event or an Alertmanager alert that reaches the agent.
- **group**: the triggers of one incident. Alertmanager or the collector forms it.
- **thread**: the run of the graph for one group. Its id is the duplicate key.
- **collector**: the part of the agent that groups the triggers.
- **queue**: the part of the agent that limits the parallel diagnoses to 3.
- **resumer**: the loop that wakes a paused thread when its condition is true.
- **fix PR**: the PR that the agent opens on the branch `agent-ops/<thread id>`.
- **approval**: the merge of the fix PR by a human.
- **check fix**: `kustomize build`, `flux-schema validate` and `helm template` on the changed tree.

## Where each part is in the repo

```text
code/agent-ops/
├── justfile                    # check: every manifest against the Kubernetes and Flux schemas
├── prek.toml                   # the hooks of the manifests: no Secret, the schemas (just check), trivy
├── .trivyignore.yaml           # the trivy findings that are on purpose, each with its file and reason
├── clusters/k3s/               # the host side, outside the folder that Flux syncs
│   ├── flux-instance.yaml      # Flux with 4 controllers, synced from main
│   └── justfile                # up and down
├── platform/                   # the folder that Flux syncs from Git
│   ├── kustomization.yaml      # the root: the namespace and the 9 Flux Kustomizations
│   ├── namespace.yaml          # the namespace agent-ops
│   ├── sync.yaml               # the 9 Flux Kustomizations and their order
│   ├── addons/
│   │   ├── traefik/            # the Gateway API config of the packaged Traefik
│   │   ├── cert-manager/       # the chart that scenario 1 breaks
│   │   ├── cnpg/               # the CloudNativePG operator, a HelmRelease
│   │   ├── k6-operator/        # the k6 Operator, a HelmRelease
│   │   ├── observability/      # kube-prometheus-stack: Prometheus and Alertmanager in monitoring
│   │   ├── postgres/           # one CloudNativePG Cluster
│   │   └── mcp/                # kubernetes-mcp-server, read-only
│   ├── apps/
│   │   └── bookinfo/           # the demo app and its route
│   └── tests/
│       └── bookinfo-load/      # the k6 load test of Bookinfo, a TestRun
├── docs/                       # this doc, the ADRs and the diagram
└── agent/, platform/agent/     # the agent and its manifests, in a later PR
.github/workflows/checks.yaml      # CI: the prek hooks on each PR
```

Each folder under `addons/` and `apps/` is one Flux Kustomization, named in `platform/sync.yaml`. `addons-traefik` goes first, and `apps-bookinfo` waits for it. `addons-postgres` waits for `addons-cnpg`, because the operator installs the CRD of the `Cluster`. The other four Kustomizations have no dependency.

| Part | File |
|---|---|
| Cluster start and Flux | [`clusters/k3s/`](../clusters/k3s/) |
| The folder that Flux syncs | [`platform/`](../platform/) |
| Commit and CI checks | [`prek.toml`](../prek.toml), [`.github/workflows/checks.yaml`](../../../.github/workflows/checks.yaml) |

## What comes next

Read the decisions in [`adr/`](adr/). The open items and the evidence for the trigger contracts are in [`docs/research/agent-ops-trigger-contracts.md`](../../../docs/research/agent-ops-trigger-contracts.md).
