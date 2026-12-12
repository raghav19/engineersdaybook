# Agentic AI ops on a local k3s cluster

Question: What is "pi durable"? Which agent tools run against a local k3s cluster? Which durable workflow engines give an agent a human approval step? Which ops use cases make a good demo for a DevOps engineer with light external services only?
Related: [trivy-terraform-prek-hook](trivy-terraform-prek-hook.md): pins trivy 0.77 from mise with the aqua checksum and cosign check, after the advisory.

Research date: 2026-11-28. Local repo state: `main` at `d0c1c53`.

Versions read (primary sources):

- `earendil-works/pi` `main` at `e652b70` (2026-11-28). npm `@earendil-works/pi-durable` latest `1.7.0`. First published 2026-09-19. MIT license.
- READMEs at `HEAD` on 2026-11-28: `containers/kubernetes-mcp-server`, `k8sgpt-ai/k8sgpt`, `k8sgpt-ai/k8sgpt-operator`, `kagent-dev/kagent`, `HolmesGPT/holmesgpt`, `GoogleCloudPlatform/kubectl-ai`, `controlplaneio-fluxcd/flux-operator`, `kubeshop/botkube`, `temporal-community/kubehealer`, `restatedev/agent`, `dapr/dapr-agents`, `argoproj/argo-workflows` docs.

Evidence tags:

- **[doc]**: an official doc page, README or maintainer blog. A URL is given.
- **[src]**: source code or a manifest in the project repo.
- **[example]**: a third-party blog post or repo. It shows what people built. It is not a primary source.
- **[inference]**: my own conclusion. No source says it.
- **UNVERIFIED**: I found only a search summary, or the proxy blocked the page.

The sandbox proxy blocked these sites: holmesgpt.dev, kagent.dev, docs.restate.dev, docs.dbos.dev, docs.dapr.io, chaos-mesh.org, aquasecurity.github.io, aurorasre.ai, polarpoint.io and cloudsecburrito.com. Where possible, I read the same doc from its GitHub source. I ran no cluster.

Related notes: [agent-substrate.md](agent-substrate.md) (kagent 1.x runs on Substrate) and [sandbox-least-privilege-kubeconfig.md](sandbox-least-privilege-kubeconfig.md) (read-only kubeconfig for an agent).

## Summary

1. **"pi durable" is `@earendil-works/pi-durable`.** It is a package in the pi monorepo of Mario Zechner. The repo was `badlogic/pi-mono` and now redirects to `earendil-works/pi`. [src]
2. **It is a durable agent harness, not a Kubernetes tool.** It stores each model turn, tool call and state change before it shows it. After a crash, it continues from the last checkpoint. It has signals, durable sleep and a `beforeTool` approval gate. [doc]
3. **The low-effort read-only tools are ready for k3s.** These are `kubernetes-mcp-server`, the Flux MCP server, k8sgpt, kubectl-ai and the HolmesGPT CLI. Each installs with one binary, `npx` or one Helm chart. [doc]
4. **kagent 1.x is high effort on k3s.** It needs Kubernetes 1.37+ with the PodCertificateRequest and ClusterTrustBundle APIs, PostgreSQL and Agent Substrate. kagent 0.x is a plain Helm install. UNVERIFIED (search summary; kagent.dev was blocked).
5. **Botkube looks inactive.** Its latest release is `v1.14.0` (2024-11-13). Its last push was 2024-12-11. [src] [inference]
6. **Human approval exists in many places.** pi-durable, kagent, HolmesGPT Remediation MCP, kubectl-ai, Temporal, Restate, DBOS, Dapr Agents and Argo Workflows each have a pause-for-approval mechanism. [doc]
7. **No public pi-durable project targets Kubernetes.** I searched GitHub for `pi-durable` with kubernetes, k8s, sre and incident. All hits are chat bots, coding agents and personal assistants. [src] [inference]

## What is pi durable

| Field | Value | Source |
|---|---|---|
| Package | `@earendil-works/pi-durable`, in `packages/durable/` of `earendil-works/pi` | [README](https://github.com/earendil-works/pi/blob/e652b70/packages/durable/README.md) [src] |
| Status | "**Experimental.** The API changes without notice between releases." | README line 3 [src] |
| Language | TypeScript, Node.js. Install: `npm install @earendil-works/pi-durable @earendil-works/pi-ai @earendil-works/chord` | README "Installation" [src] |
| Storage | Memory, IndexedDB, SQLite (WAL), JSONL, Cloudflare Durable Object. The README tells you to use SQLite for long-running agents. | README "Storage" [src] |
| Crash recovery | "If the process dies mid-turn, reopening the storage picks the work up where it stopped." | README intro [src] |
| Idempotent input | A retried `submit()` with the same `requestId` returns the existing submission. | README "Persist and Resume" [src] |
| Signals | "A signal is a typed JSON value delivered to a live task from outside: a webhook's result, a person's answer." | README "Signals" [src] |
| Tools that park | A tool returns `{ kind: "sleep", signals, until }` to wait for a CI webhook or a person. While it waits, it holds no process. | README "Tools that park", example 40 [src] |
| Approval gate | A `beforeTool` hook returns `{ sleep: ... }` until an approval signal arrives, or `{ block: ... }` when it expires. | README "Gates before a tool runs", example 44 [src] |
| LLM backends | Through `pi-ai`: Anthropic, OpenAI, Gemini and others, plus "Any OpenAI-compatible API: Ollama, vLLM, LM Studio" | [pi-ai README line 98](https://github.com/earendil-works/pi/blob/e652b70/packages/ai/README.md) [src] |
| MCP client | `@earendil-works/pi-mcp`: a standalone MCP client with stdio and Streamable HTTP transports | [pi-mcp README](https://github.com/earendil-works/pi/blob/e652b70/packages/mcp/README.md) [src] |
| Telemetry | Optional OpenTelemetry-style spans and metrics (`pi.durable.phase.duration`, `pi.durable.tasks.active`) | README "Quick Start" [src] |

Other "durable pi" repos are built on this package. They are not the package itself:

- [`disler/durable-pi`](https://github.com/disler/durable-pi): a playground and agent network. [example]
- [`earendil-works/pi-durable-cloudflare`](https://github.com/earendil-works/pi-durable-cloudflare): the maintainers' example on Durable Objects. [src]
- [`Crokily/pi-durable-bot`](https://github.com/Crokily/pi-durable-bot): a Slack coworker bot. It "picks up after being killed mid-task". [example]
- [`smixs/pi-durable-telegram`](https://github.com/smixs/pi-durable-telegram): an always-on agent behind a Telegram gateway. [example]
- [`vercel-labs/durable-harness`](https://github.com/vercel-labs/durable-harness): runs Pi and other harnesses on the Vercel Workflow SDK. [example]

How pi-durable fits on k3s [inference]:

- Run one replica with a PVC on the k3s `local-path` provisioner, and keep SQLite on it. The README says that one owner must hold the storage. That rule applies to the browser IndexedDB backend. I assume it applies to SQLite too.
- Connect it to `kubernetes-mcp-server` or the Flux MCP server through `pi-mcp`.
- A small HTTP handler turns an Alertmanager webhook into `submit()`, and a Slack button into `harness.signal()`.

## Repo assets to reuse

- `code/ephemeral-env/`: k3s v1.37 with Traefik, Istio, Prometheus, Kiali and the Boutique, delivered by Flux. This is the target cluster and the demo workload for every use case below. [src]
- `code/mcp-sandbox/part-3-mcp-guardrails/`: a k3s gateway in front of MCP servers, with Dex login, per-user grants, argument and result checks (ext-mcp) and SPIRE mTLS. Put `kubernetes-mcp-server` or the Flux MCP server behind it, and the ops agent gets an audit trail. [src]
- `code/mcp-sandbox/part-1-lethal-trifecta/`: a prompt-injection proof of concept. Alert text and pod logs are untrusted input to an ops agent, so the same threat applies. [src]
- `code/agent-workload-identity/`: one SPIFFE ID for each agent microVM. Use it later to give the ops agent its own identity. [src]
- `code/platform-engineering/`: no README. It has the Boutique app, Backstage with the Kubernetes and MCP actions plugins, and a Traefik gateway. Backstage can show agent findings per owner. [src] [inference]
- `code/devk8s-kind-wsl2/`: a kind cluster on WSL2, pinned to node `v1.33.7`. That is too old for kagent 1.x, which needs 1.37. [src]
- `.claude/skills/gitops-cluster-debug`, `gitops-knowledge`, `gitops-repo-audit`: Flux skills. `gitops-cluster-debug` calls the Flux MCP server. The use cases below can reuse these prompts. [src]

## Tools

| Name | What | k3s effort | LLM backends | Write / guardrails | Link |
|---|---|---|---|---|---|
| kubernetes-mcp-server (`containers/`) | MCP server for Kubernetes. Toolsets: `core`, `helm`, `observability/metrics` (Prometheus), `observability/logs` (Loki), `tekton` and others. | Low: `npx kubernetes-mcp-server@latest` or `helm install ... oci://ghcr.io/containers/charts/kubernetes-mcp-server` | None of its own. The MCP client picks the model. | `read_only`, `disable_destructive`, `denied_resources`, `confirmation_rules`. The README calls them "best-effort guardrails" and says RBAC "is the access control to rely on". | [README](https://github.com/containers/kubernetes-mcp-server), [configuration.md](https://github.com/containers/kubernetes-mcp-server/blob/main/docs/configuration.md) [doc] |
| Flux Operator MCP server | Flux status, events, logs, dependency graphs, reconcile, suspend, resume, server-side diff. | Low: Homebrew binary on the host, or in-cluster through a ResourceSet. | None of its own (MCP). | `--read-only` defaults to `false`. It removes reconcile, suspend, resume, apply and delete, and keeps the dry-run `diff_kubernetes_manifest`. `--mask-secrets` defaults to `true`. The in-cluster Deployment gets `cluster-admin`, so set `readonly: true`. AGPL-3.0. | [cmd/mcp README](https://github.com/controlplaneio-fluxcd/flux-operator/blob/main/cmd/mcp/README.md), [config](https://fluxoperator.dev/docs/mcp/config/) [doc] |
| k8sgpt (CLI + operator) | Analyzers scan the cluster. `--explain` asks an LLM. `k8sgpt serve --mcp` is an MCP server. The operator writes `Result` CRs and can send them to a Slack sink. | Low: CLI, or `helm install release k8sgpt/k8sgpt-operator` | openai, ollama, localai, azureopenai, bedrock, google, litellm and others | `--anonymize`. Operator auto-remediation is "alpha and opt-in". It is deny-by-default and changes one image field only. It dry-runs the patch. It has no rollback. | [k8sgpt](https://github.com/k8sgpt-ai/k8sgpt), [operator](https://github.com/k8sgpt-ai/k8sgpt-operator), [AUTO_REMEDIATION.md](https://github.com/k8sgpt-ai/k8sgpt-operator/blob/main/AUTO_REMEDIATION.md) [doc] |
| HolmesGPT (CNCF sandbox) | Investigation agent. Toolsets: Kubernetes, Prometheus, Loki, Helm, ArgoCD, GitHub MCP. Fetches AlertManager alerts. Operator mode adds `HealthCheck` and `ScheduledHealthCheck` CRDs that post to Slack. | Low for the CLI. Medium for Helm plus the operator (alpha). | Many through LiteLLM. Ollama is "experimental", and "Tool-calling capabilities are limited". | "By design, HolmesGPT has read-only access". The optional Remediation MCP add-on sends every write through `run_kubectl_command`, which always needs human approval. | [README](https://github.com/HolmesGPT/holmesgpt), [ollama.md](https://github.com/HolmesGPT/holmesgpt/blob/master/docs/ai-providers/ollama.md), [remediation MCP](https://github.com/HolmesGPT/holmesgpt/blob/master/docs/data-sources/builtin-toolsets/kubernetes-remediation-mcp.md), [operator](https://github.com/HolmesGPT/holmesgpt/blob/master/docs/operator/index.md) [doc] |
| kagent (CNCF) | Agents as CRDs, with a UI. MCP tool servers for Kubernetes, Istio, Helm, Argo, Prometheus and Grafana. A2A API. | High for 1.x: Substrate, PostgreSQL and the certificate APIs. Medium for 0.x: two Helm charts. UNVERIFIED (search summary) | OpenAI, Azure OpenAI, Anthropic, Vertex AI, Ollama, or a gateway | `requireApproval` on tool bindings shows Approve and Reject in the UI. It works for declarative agents only. UNVERIFIED (search summary) | [README](https://github.com/kagent-dev/kagent), [HITL docs](https://kagent.dev/docs/kagent/1.x/agents/human-in-the-loop/) [doc] |
| kubectl-ai (Google) | A natural-language kubectl agent in the terminal. Can be an MCP server or an MCP client. | Low: install script or `kubectl krew install ai` | gemini (default), vertexai, openai, azopenai, grok, bedrock, ollama, llama.cpp | `skipPermissions: false` by default, so it asks before "resource-modifying commands". | [README](https://github.com/GoogleCloudPlatform/kubectl-ai) [doc] |
| Botkube | A chat bot for Kubernetes alerts and commands. | Medium (Helm plus a Slack app) | UNVERIFIED | UNVERIFIED | [repo](https://github.com/kubeshop/botkube). Last release `v1.14.0`, 2024-11-13. Inactive. [src] [inference] |

## Durable workflow engines with an approval step

| Engine | Approval mechanism | Ops example | Source |
|---|---|---|---|
| pi-durable | `beforeTool` gate sleeps on a signal with a deadline. `harness.signal()` delivers the answer. | None found for Kubernetes. | README "Gates before a tool runs" [src] |
| Temporal | Workflow signals `approve` and `reject`, and a query for status | `temporal-community/kubehealer`: an MCP tool starts a `HealerWorkflow` on a kind cluster. "Kill the MCP server mid-heal → the Temporal workflow keeps running." | [kubehealer](https://github.com/temporal-community/kubehealer) [example] |
| Restate | A durable promise (awakeable). The agent suspends until an HTTP call resolves it. | Reference agent only, not ops: `restatedev/agent` ("Human approval: Wait durably for a decision"). | [restatedev/agent](https://github.com/restatedev/agent), [docs](https://docs.restate.dev/ai/patterns/human-in-the-loop) [doc]. The docs page is UNVERIFIED (blocked). |
| DBOS | `DBOS.recv(timeout_seconds=3600)` waits. `DBOS.send(agent_id, response)` wakes it. Needs only PostgreSQL. | Agent inbox example, not ops. | [agent-inbox.md](https://github.com/dbos-inc/dbos-docs/blob/main/docs/python/examples/agent-inbox.md) [doc] |
| Dapr Agents | `before_tool_call` hook returns `RequireApproval(...)`. The workflow waits on an external event. | Example "Human Approval". "Drasi Change-Driven Agents on Kubernetes" | [examples README](https://github.com/dapr/dapr-agents/blob/main/examples/README.md) [doc] |
| Argo Workflows + Events | A `suspend` step, then `argo resume`. The Argo Server accepts webhooks at `/api/v1/events/{namespace}/{discriminator}`. | A design proposal only: Alertmanager → Argo Events → WorkflowTemplate → suspend → agent. | [suspending.md](https://github.com/argoproj/argo-workflows/blob/main/docs/walk-through/suspending.md), [events.md](https://github.com/argoproj/argo-workflows/blob/main/docs/events.md) [doc]. [charchess/vixens#4074](https://github.com/charchess/vixens/issues/4074) [example] |

## Use cases, ranked by value to effort

All use cases use the `code/ephemeral-env` k3s cluster and the Boutique as the workload. Give every agent a read-only ServiceAccount first. Only use case 2 adds a write path.

### 1. Alert → agent triage → Slack summary (fits pi durable)

- **Goal:** A firing alert or a CrashLoopBackOff gets a root-cause summary in Slack in under a minute.
- **Components:** Prometheus and Alertmanager (already in ephemeral-env). An agent: HolmesGPT CLI, k8sgpt operator with its Slack sink, or pi-durable with `kubernetes-mcp-server` in `read_only` mode with the `core`, `observability/metrics` and `observability/logs` toolsets. A Slack or Discord webhook.
- **Steps:** (1) Deploy the agent with a read-only ServiceAccount. (2) Add an Alertmanager webhook receiver that points at the agent. (3) Break a Boutique Deployment with a bad image or a low memory limit. (4) Read the summary in Slack.
- **Why it demos well:** It is fast and visual, and it is safe to run live. Third-party projects do the same, e.g. [`j0sh3rs/argus`](https://github.com/j0sh3rs/argus) (HolmesGPT, Alertmanager to Discord). [example]
- **pi-durable fit:** Use the alert fingerprint as `requestId`, so a repeated webhook does not start a second investigation. [src] [inference]
- **External deps:** an LLM API (or Ollama) and a Slack webhook.
- **Risk:** Low. Alert text and logs can carry prompt injection (see `mcp-sandbox/part-1`). Logs can leak secrets to the LLM API. Use k8sgpt `--anonymize` or Flux `--mask-secrets` where they apply.

### 2. Durable fix with human approval, which survives a restart (fits pi durable best)

- **Goal:** The agent proposes `kubectl rollout undo` or a scale-up. It waits for a person to click Approve in Slack, then applies the fix and checks that it worked.
- **Components:** pi-durable with a `beforeTool` approval gate (README example 44). A write tool scoped by RBAC to one namespace. A Slack interactive message whose callback calls `harness.signal()`.
- **Steps:** (1) Start from use case 1. (2) Add one write tool, gated. (3) Store SQLite on a PVC. (4) In the demo, delete the agent pod while it waits for approval. Restart it, approve, and watch the fix apply.
- **Why it demos well:** "Kill it mid-task and it continues" is the same demo that KubeHealer uses with Temporal. [example] HolmesGPT Remediation MCP and kagent `requireApproval` show the same idea without the durability.
- **External deps:** an LLM API and a Slack app (interactive messages need a public callback URL; a tunnel works). [inference]
- **Risk:** Medium. The approval binds to the arguments, and "a later hook that rewrites them can run the call with arguments nobody approved". [src] Keep the write RBAC narrow.

### 3. Agent opens a GitOps PR to fix drift or a broken release (fits pi durable)

- **Goal:** The agent finds a failing Flux Kustomization or HelmRelease, writes the fix in Git and opens a PR. Flux applies it after the merge.
- **Components:** Flux MCP server with `--read-only=true` (the `diff_kubernetes_manifest` dry run stays available). The GitHub MCP server or `gh`. The `gitops-cluster-debug` skill as the prompt base.
- **Steps:** (1) Break a value in the Flux source. (2) The agent reads Flux status and events. (3) It runs a server-side diff of its fix. (4) It opens a PR. (5) A pi-durable tool parks on the CI result webhook (README example 40), then reports.
- **Why it demos well:** The agent never writes to the cluster. Git stays the single source of truth. A third-party blog does this for ArgoCD with an LLM step that sorts each drift into harmless, needs-review or risky: [Polarpoint](https://www.polarpoint.io/blog/2026/04/07/gitops--ai-drift-detection-catch-it-before-prod/). [example] UNVERIFIED (blocked).
- **External deps:** a GitHub repo, an LLM API and a GitHub token with a narrow scope.
- **Risk:** Low to medium. Flux Kustomizations revert hand edits on each interval. A HelmRelease does not revert them unless `driftDetection.mode: enabled` is set. UNVERIFIED (search summary).

### 4. Chaos experiment → agent RCA scorecard

- **Goal:** Inject a known fault, let the agent find the cause, and score the answer against the injected fault.
- **Components:** Chaos Mesh on k3s with `--set chaosDaemon.runtime=containerd --set chaosDaemon.socketPath=/run/k3s/containerd/containerd.sock` ([install doc](https://github.com/chaos-mesh/website/blob/master/docs/production-installation-using-helm.mdx)) [doc]. HolmesGPT, k8sgpt and your pi-durable agent as contestants.
- **Steps:** (1) Install Chaos Mesh. (2) Write five PodChaos, NetworkChaos and StressChaos manifests against the Boutique. (3) Run each agent on each fault. (4) Record whether each answer names the right cause, and how long it took.
- **Why it demos well:** It gives a real comparison, not only a show. Aurora ran a similar test of 19 faults on kind. It reports that HolmesGPT 0.43.0 got 31 of 38 runs correct, and that K8sGPT reported "No problems detected" on 6 faults. Aurora sells a competing product. UNVERIFIED (search summary; blocked).
- **External deps:** an LLM API.
- **Risk:** Low on a lab cluster. Chaos Mesh runs a privileged daemon. Keep it off shared clusters.

### 5. Scheduled health checks and deployment checks

- **Goal:** An agent checks Boutique health every hour and after each rollout, and posts to Slack only when something is wrong.
- **Components:** HolmesGPT operator `ScheduledHealthCheck` and `TriggeredHealthCheck` CRDs (alpha), or a pi-durable task that uses `sleepUntil` in a loop.
- **Why it demos well:** The agent finds the problem before a person does.
- **External deps:** an LLM API and Slack.
- **Risk:** Low. Each check costs at least one LLM call. Start with an hourly or daily schedule. [doc]

### 6. Security scan triage

- **Goal:** The agent reads Trivy Operator reports, ranks the findings by exposure, and opens one GitHub issue for each real risk.
- **Components:** Trivy Operator (12 CRDs, including `VulnerabilityReport` and `ConfigAuditReport`). The `core` toolset of `kubernetes-mcp-server` can read CRDs [inference]. The GitHub MCP server.
- **Why it demos well:** It reduces noise for a well-known pain point. A third-party post builds a read-only MCP security console on Trivy, Kubescape and Kyverno CRDs ([cloudsecburrito](https://cloudsecburrito.com/building-an-oss-kubernetes-security-console-with-mcp/)). [example] UNVERIFIED (blocked).
- **Risk:** Medium. The Trivy ecosystem had a supply-chain compromise ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23), 2026-03-21). It also had a path traversal through a crafted database ([GHSA-mcj4-mphf-j9ff](https://github.com/advisories/GHSA-mcj4-mphf-j9ff)). Pin versions and image digests. [doc]

### 7. Rightsizing PR

- **Goal:** The agent turns resource recommendations into a PR that changes requests and limits in the Flux repo.
- **Components:** [`robusta-dev/krr`](https://github.com/robusta-dev/krr) ("Prometheus-based Kubernetes Resource Recommendations") [doc]. Prometheus from ephemeral-env. The GitHub MCP server.
- **Why it demos well:** It is concrete, low risk and easy to review.
- **Risk:** Low. A lab cluster has little traffic, so the recommendations mean little. [inference]

Rank rationale [inference]: Use cases 1 and 2 reuse one agent and show the core value of pi-durable. Use case 3 reuses the Flux skills that the repo already has. Use cases 4 to 7 each add a new component.

## Open questions

1. Can pi-durable run on SQLite on a k3s `local-path` PVC with a single replica, and recover after a pod is deleted? Test it with use case 2.
2. Does k3s v1.37.1 turn on the certificate APIs that kagent 1.x needs, or do they need `--kube-apiserver-arg` flags? See [agent-substrate.md](agent-substrate.md).
3. Which local Ollama model gives reliable tool calls for these MCP toolsets? HolmesGPT warns that local tool calling is limited.
