# A deterministic harness for the Kubernetes manifests of gpu-inference

Question: Which tools and controls give a strong, deterministic check of agent-written Kubernetes and Flux manifests in `code/gpu-inference/` at each phase (edit, commit, CI, live deploy)? How can the agent sandbox deploy to a local kind or k3s cluster on the host, and check its health before it opens a PR?

Source: read on 2026-12-15. `fluxcd/flux-schema` at `v0.18.1` (README, `docs/manifests-validation.md`, `catalog/README.md`, `internal/validator/defaults.go`). `controlplaneio-fluxcd/schema-catalog` at `main` (README, `web/src/ui/views/cli.ts`, `LICENSE`). `fluxcd/kustomize-controller` `docs/spec/v1/kustomizations.md` at `v1.10.3`. `fluxcd/source-controller` `docs/spec/v1/ocirepositories.md` at `v1.10.3`. `fluxcd/flux2-kustomize-helm-example` `.github/workflows/` at `main`. `kubernetes/website` `docs/reference/using-api/api-concepts.md` at `main`. `yannh/kubeconform` README at `v0.8.0`. `kubernetes-sigs/kubectl-validate` README at `main`. `kubernetes-sigs/kind` docs and `pkg/cluster/internal/providers/docker/provision.go` at `v0.33.0`. `k3d-io/k3d` `docs/usage/registries.md` and `pkg/runtimes/docker/translate.go` at `v5.9.0`. `kyverno/chainsaw` docs at `v0.2.15`. `kyverno/website` `kyverno_apply.md` at `main`. `homeport/dyff` README at `v1.12.0`. `stackrox/kube-linter` `.pre-commit-hooks.yaml` at `HEAD`. The latest release page of each tool in the table "Tools and versions". Issue #708 and its five comments. Spikes in the agent sandbox with flux-schema 0.18.1, flux 2.10.2, kustomize 5.8.3 and trivy 0.77.0. No command ran against a cluster.

Related: [flate-offline-flux-check](flate-offline-flux-check.md): replaces the Chainsaw proposal of section 2. `flate` renders and compares the Flux tree offline, and a partial spec works with Kustomize only.
Related: [gitleaks-kubernetes-secrets](gitleaks-kubernetes-secrets.md): adds the secret check. gitleaks misses a plain Secret in Helm-rendered YAML, read on 2026-12-24.
Related: [github-ci-result-for-agent-hook](github-ci-result-for-agent-hook.md): agrees with "Async hooks for the live result". Adds that the doc gives no upper limit for `timeout`, read on 2026-12-16.
Related: [k3d-rootless-engines](k3d-rootless-engines.md): kind documents rootless Docker, and k3d does not.
Related: [kubernetes-guardrails-an-admin-cannot-change](kubernetes-guardrails-an-admin-cannot-change.md): agrees that cluster-admin on a k3d node can reach the host, and adds the rules that stop it.

Evidence tags: **[doc]** a docs page or README of the project. **[src]** source code at the named tag. **[release]** the release page. **[repo]** a file in this repo. **[spike]** a command in the agent sandbox on 2026-12-15. **[inference]** a conclusion that no source states.

Related notes. I reused their facts and did not read their sources again: [rendered-manifest-pattern](rendered-manifest-pattern.md), [manifest-diff-ci](manifest-diff-ci.md) (`flate diff`, `flux-local`), [flux-app-of-apps-equivalent](flux-app-of-apps-equivalent.md), [sandbox-least-privilege-kubeconfig](sandbox-least-privilege-kubeconfig.md), [karpenter-kwok-k3s](karpenter-kwok-k3s.md), [agent-harness-controls](agent-harness-controls.md), [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md), [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md), [opentofu-and-hcl-contract-tools](opentofu-and-hcl-contract-tools.md) (Chainsaw assertion trees), [ephemeral-env-platform-gaps](ephemeral-env-platform-gaps.md), [agent-benchmark-low-memory](agent-benchmark-low-memory.md) (k3s memory), [long-running-agent-handoff](long-running-agent-handoff.md) (the handoff rules for a long run).

## Answer

1. **flux-schema is the strongest offline schema check, and the owner's lean is right.** It rejects unknown fields, wrong types and bad patterns, and it runs the CEL rules (`x-kubernetes-validations`) of each CRD with the engine of the API server. kubeconform has no CEL. The spike caught a restricted Karpenter label, a bad `Gt` requirement and an HTTPRoute path with no `/`. All three are CEL rules. [spike]
2. **Its catalog floats.** The `default` location is the `main` branch of `fluxcd/flux-schema` on GitHub. The `ecosystem` location is the newest upstream release of each project, rebuilt each day. So a hook result can change with no repo change. Pin the Kubernetes and Flux minors with the versioned URLs. Extract the CRDs of each pinned chart into a repo folder with `flux schema extract crd`. [src] [doc] [inference]
3. **Envoy AI Gateway is not in any catalog.** `aigateway.envoyproxy.io` has no schema. Only `flux schema extract crd` from the chart CRDs covers it. [spike]
4. **No offline tool sees admission webhooks or server defaults.** Only a server-side dry run sees them, and a dry run needs the same RBAC as the real write. The sandbox proxy allows only `GET` and `HEAD` to the cluster. [doc] [repo]
5. **The spec-vs-manifest check has no native tool like `terraform test`.** The closest match is a Chainsaw assertion tree (a partial object) on the rendered manifests. A full rendered-manifest diff (`flate diff`, `dyff`) shows each change but has no notion of an approved end state. [doc] [inference]
6. **The live gate can be pull-only.** The agent pushes a preview artifact to `ghcr.io/raghav19/*` (the proxy allows this now). Flux on a disposable cluster follows the preview tag. The agent reads the result with `kubectl wait` and `flux get`, which are `GET` calls. The sandbox needs no write to the cluster. [repo] [doc] [inference]
7. **Use kind for the disposable cluster, not the host k3s.** kind runs upstream kubeadm Kubernetes, the same image in CI (`helm/kind-action`) and on the host, pinned by digest. The host k3s already runs agent-ops. The add-ons need cluster-wide rights, so a preview must not share that cluster. [doc] [repo] [inference]

## Tools and versions

Latest release on 2026-12-15, from each release page. "Hook" means that the tool can run as a prek hook with no cluster.

| Tool | Version, date | Maintained | Needs a cluster | Hook | mise short name |
|---|---|---|---|---|---|
| flux-schema | v0.18.1, 2026-12-07 | yes (Flux org, "preview") | no. Schemas from the network, or a local folder | yes, `system` | no. Installed as `github:fluxcd/flux-schema` [repo] |
| flux CLI | v2.10.2, 2026-12-10 | yes | `build --dry-run`: no. `diff`: yes | yes, `build` | `flux2` |
| kustomize | 5.8.3 installed [repo] | yes | no | yes | `kustomize` |
| kubeconform | v0.8.0, 2026-06-04 | yes | no | yes | `kubeconform` |
| kubectl-validate | v0.0.4, 2024-05-29 | stale | no | yes | no |
| kube-linter | v0.8.3, 2026-03-10 | yes | no | yes, upstream `.pre-commit-hooks.yaml` | `kube-linter` |
| trivy (Kubernetes misconfig) | 0.77.0 installed [repo] | yes | no | yes | `trivy` |
| Kyverno CLI | v1.20.0, 2026-11-12 | yes (graduated) | no (`apply --resource`) | yes | `kyverno` |
| Polaris | v10.2.8, 2026-12-10 | yes | no (`audit --audit-path`) | yes | `polaris` |
| Pluto | v5.24.7, 2026-12-10 | yes | no (`detect-files`) | yes | `pluto` |
| kubent | 0.7.3, 2024-08-30 | stale | yes | no | `kubent` |
| Chainsaw | v0.2.15, 2026-05-06 | yes (Kyverno org) | `assert` on files: no. e2e: yes | yes | no |
| KUTTL | v0.29.0, 2026-11-19 | yes | yes | no | no |
| dyff | v1.12.0, 2026-04-26 | yes | no | yes | `dyff` |
| kind | v0.33.0, 2026-08-26, default node `v1.37.0` | yes | is the cluster | - | `kind` |
| k3d | v5.9.0, 2026-06-02 | yes | is the cluster | - | `k3d` |
| k3s | v1.37.3+k3s1, 2026-12-02 | yes | is the cluster | - | - |
| KWOK | v0.8.0, 2026-06-23 | yes | yes | - | `kwokctl` |
| llm-d-inference-sim | v1.1.0, 2026-12-03 | yes (llm-d) | yes | - | - |

The mise column comes from `mise registry` in the sandbox. [spike]

## 1. Schema validation

| Claim | Source |
|---|---|
| flux-schema rejects unknown fields, wrong types and missing required fields. It rejects duplicate YAML keys, and checks `metadata` names and labels against the API server rules. | [doc] flux-schema README "Features" |
| It evaluates the `x-kubernetes-validations` CEL rules "using the same engine as the Kubernetes API". CEL runs only after the JSON Schema check passes. `--skip-cel-rules` turns CEL off. | [doc] `docs/manifests-validation.md` "CEL validation rules" |
| flux-schema builds a directory with a `kustomization.yaml` as kustomize-controller does (`--load-restrictor=LoadRestrictionsNone`). It reads remote bases from the network. A `kind: Component` folder fails the build: exclude it with `--skip-file`. | [doc] same page "Kustomize build" |
| `--envsubst-file` applies Flux `postBuild.substitute` variables before the check. Without it, `namespace: ${NS:=web}` failed the DNS-1123 rule. With it, the namespace was `lab`. | [doc] same page. [spike] |
| The `default` location is `https://raw.githubusercontent.com/fluxcd/flux-schema/main/catalog/latest/`. It floats with the `main` branch, not with the binary version. | [src] `internal/validator/defaults.go` |
| The built-in catalog holds Kubernetes v1.37.3, Gateway API v1.7.0, Flux v2.10.1, Flagger v1.45.0 and Flux Operator v0.64.0. | [doc] `catalog/README.md` |
| `ecosystem` resolves to `https://schemas.fluxoperator.dev/catalog`. It is "refreshed daily from upstream stable releases". It keeps versioned snapshots only for the six newest minors of Kubernetes, OpenShift and Flux, for example `.../catalog/versions/kubernetes/v1.35`. "A pin addresses a minor and always serves its latest patch." | [doc] schema-catalog README. [src] `web/src/ui/views/cli.ts` |
| The `flux-schema-catalog` MCP server is `https://schemas.fluxoperator.dev/mcp`, from `controlplaneio-fluxcd/schema-catalog`. It serves the same catalog (131 projects, 9,742 schemas). The repo license is AGPL-3.0. flux-schema itself is Apache-2.0. | [doc] schema-catalog README, `LICENSE`. [repo] `.devcontainer/configs/managed-settings.json` |
| The catalog shows Karpenter v1.15.3, KEDA v2.21.1, Envoy Gateway v1.10.1, Gateway API Inference Extension v1.6.2, Prometheus Operator v0.96.0, External Secrets v2.15.0 and 29 ACK controllers. It has no `aigateway.envoyproxy.io` kind. | [spike] MCP `list_projects`, `grep_catalog` |
| The container image `ghcr.io/fluxcd/flux-schema` holds the default catalog in `/catalog/latest/` for offline use. | [doc] `docs/manifests-validation.md` "Docker" |
| kubeconform `-strict` rejects extra properties and duplicate keys. It reads CRD schemas from datreeio/CRDs-catalog (MIT, not archived, pushed 2026-12-15) or from local files. It "only validates manifests using the official Kubernetes OpenAPI specifications". Server-side checks are out of scope. | [doc] kubeconform README "Limits". GitHub API for CRDs-catalog |
| kubectl-validate uses "the same code as the server-side". Its last release is v0.0.4 of 2024-05-29. | [doc] README. [release] |
| A server-side dry run (`?dryRun=All`) runs admission controllers, defaulting and schema checks, and stores nothing. "Authorization for dry-run and non-dry-run requests is identical." | [doc] `api-concepts.md` "Dry-run", "Dry-run authorization" |
| `kubectl` sends `--validate=true` by default, which is strict server-side field validation. | [doc] `api-concepts.md` "Field validation" |
| `flux build kustomization --dry-run` builds offline with a local Flux Kustomization file and applies `postBuild.substitute`. It skips substitutions from Secrets and ConfigMaps. | [doc] `flux build kustomization --help`. [spike] |
| `flux diff kustomization` builds, runs a server-side dry run, and prints the diff. Exit 0: no difference. Exit 1: differences. | [doc] `flux diff kustomization --help` |
| `flux migrate -f .` rewrites Flux objects to the newest API version. The Flux example fails CI when `git diff` is not empty after it. | [doc] `flux migrate --help`. [src] `flux2-kustomize-helm-example` `test.yaml` |

Spike results with flux-schema 0.18.1, `-s default -s ecosystem` [spike]:

| Input | Result |
|---|---|
| Deployment with `replica: 2` | `additional properties 'replica' not allowed` |
| Deployment with `replicas: "one"` | `got string, want null or integer` |
| Flux Kustomization with `interval: 10x`, `sourceRef.kind: Bucketz` | pattern error, enum error |
| NodePool with `budgets[0].nodes: "abc"` | pattern error |
| ScaledObject with `maxReplicaCountt` | additional property error |
| NodePool with key `karpenter.sh/nodepool`, and `Gt` with two values | two CEL errors. `--skip-cel-rules` passed it. |
| HTTPRoute with path `no-slash` | CEL error |
| NodePool and ScaledObject with `-s default` only | `schema not found`, exit 1 |

What each check sees:

| Check | Unknown field | Type, pattern | CRD version | CEL rules | Webhooks, defaults | Cluster |
|---|---|---|---|---|---|---|
| `kustomize build` | no | no | no | no | no | no |
| `flux build ks --dry-run` | no | no | no | no | no | no |
| kubeconform `-strict` | yes | yes | yes, with CRD schemas | no | no | no |
| flux-schema | yes | yes | yes | yes | no | no |
| `kubectl apply --dry-run=server`, `flux diff` | yes (strict) | yes | yes | yes | yes | yes, write RBAC |

## 2. Spec-vs-manifest check

The Terraform check applies the spec into a mock state and plans the code against it (#708). Kubernetes has no mock apply. [repo] [inference]

| Option | What it checks | Fit |
|---|---|---|
| Chainsaw assertion tree on the rendered manifests | A partial object: listed keys only, lists by position, JMESPath expressions. The opentofu note found that `chainsaw assert -f tree.yaml -r file` reads the input as a Kubernetes object, so a rendered manifest fits with no `script` step. | Best fit. The spec becomes a Chainsaw file, not free YAML. It does not catch an extra object. [doc] [inference] |
| Golden rendered manifest plus `flate diff` or `dyff between --set-exit-code` | Each change, exit 1 on a difference. | Good for review. It has no "approved end state" and fails on each harmless change. [doc] [inference] |
| Spec applied to a kind cluster, then `kubectl diff` with the code | The exact pattern of the Terraform check, with server defaults. | Strongest, but needs a write path to a cluster. [inference] |
| Chainsaw `assert` on the live objects after the Flux sync | The live state matches the spec. Assert steps only read. With an existing namespace, Chainsaw does not create or delete it. | The live-phase form of the same file. [doc] Chainsaw `general/namespace.md`, `operations/assert.md` |

## 3. Lint and policy

| Claim | Source |
|---|---|
| kube-linter ships an upstream `.pre-commit-hooks.yaml` with `kube-linter`, `kube-linter-system` and `kube-linter-docker`. | [src] |
| flux-schema, kubeconform, Polaris, Pluto, Kyverno, Chainsaw and trivy ship no `.pre-commit-hooks.yaml` (404). They run as `system` hooks. | [spike] |
| `trivy config --misconfig-scanners=kubernetes --skip-check-update` ran 99 checks on one Deployment in 0.5 s with no network. It found 17 failures and exited 0. Add `--exit-code 1` and a severity filter. | [spike] |
| `kyverno apply <policy> --resource <file>` evaluates policies offline. `--cluster` reads a cluster. | [doc] `kyverno_apply.md` |
| Pluto `detect-files` and `flux migrate -f` find deprecated APIs offline. kubent reads a cluster and has had no release since 2024-08. | [doc] [release] |

The Terraform choice was "no conftest, no CUE" (#708). Kyverno policies are YAML and CEL, not Rego. They are policy code all the same. [repo] [inference]

## 4. Live validation and health checks

| Claim | Source |
|---|---|
| `spec.wait: true` health-checks all applied objects and ignores `spec.healthChecks`. | [doc] `kustomizations.md` "Wait" |
| `healthChecks` covers Deployments, StatefulSets, Jobs, HelmReleases and custom resources that kstatus can read. | [doc] "Health checks" |
| `healthCheckExprs` sets CEL `inProgress`, `failed` and `current` for a custom resource. A wrong field path makes the controller wait until the timeout. | [doc] "Health check expressions" |
| `dependsOn` applies a Kustomization only after the others are `Ready`. | [doc] "Dependencies" |
| `spec.serviceAccountName` makes the controller impersonate a ServiceAccount. | [doc] "Service account reference" |
| The Flux example e2e job: `helm/kind-action` with `kindest/node:v1.36.1`, `flux install`, a GitRepository on the branch, then `kubectl wait kustomization/... --for=condition=ready --timeout=5m`, `kubectl wait helmrelease/...`, a `curl` through the gateway, and `flux tree ks` and controller logs on failure. | [src] `e2e.yaml` |
| An `OCIRepository` with `ref.tag` follows the tag at each `interval`. `spec.insecure: true` allows a plain-HTTP registry. | [doc] `ocirepositories.md` |
| Part 3 already uses `wait: true` in each stack Kustomization. | [repo] `code/mcp-sandbox/part-3-mcp-guardrails/sync/local-k3s/infra/secrets/stack.yaml` |

GPU parts on a cluster with no GPU [inference unless tagged]:

| Part | On kind | How |
|---|---|---|
| Karpenter NodePools, disruption | yes, fake nodes | KWOK provider, image built with `ko` ([karpenter-kwok-k3s](karpenter-kwok-k3s.md), measured on k3d) |
| A GPU node | fake | a KWOK node with `nvidia.com/gpu` capacity. Pods on it never run a container, so their health is fake. |
| vLLM | replaced | a `preview` overlay with `llm-d-inference-sim` v1.1.0. It emulates the vLLM API and metrics on a CPU. [release] |
| KEDA, the EPP, Envoy Gateway, Envoy AI Gateway, Prometheus, Grafana | yes | real pods against the simulator |
| EC2NodeClass, ACK, AWS Load Balancer Controller, ESO with Secrets Manager, NVIDIA device plugin | skip | they need AWS or a GPU. Check them with flux-schema only. |

## 5. A local cluster on the host

Facts of this repo [repo]:

- The proxy allows `CONNECT`, `GET` and `HEAD` to the host `kubernetes`, which points to the host gateway (k3s on port 6443). A write gets `403`. See `.devcontainer/policy/agent.yaml`, `.devcontainer/docs/networking.md`.
- The proxy swaps the placeholder token for `KUBE_TOKEN` of the ServiceAccount `sandbox-reader` (no Secrets, no write verbs). `code/agent-ops/platform/addons/sandbox-access/rbac.yaml`.
- The proxy can write to `ghcr.io` only under `/v2/raghav19/*`.
- `kubectl auth can-i` and `auth whoami` send a `POST`, so the proxy refuses them.

| Claim | Source |
|---|---|
| kind and k3d run each node as a privileged container. So cluster-admin on the cluster can reach root on the host. | [src] kind `provision.go` L221-226, k3d `translate.go` L125-127. [inference] for the effect |
| kind binds the API server to `127.0.0.1` by default and warns: "think thrice before exposing your kind cluster". | [doc] kind `configuration.md` |
| kind makes its own Docker network `kind`. | [doc] kind `known-issues.md` |
| A kind local registry is a container `kind-registry`. Pod specs use `localhost:5001`. Code inside a pod, such as source-controller, must use `kind-registry:5000` over HTTP. | [doc] kind `local-registry.md` |
| kind v0.33.0 node images must be pinned by `@sha256` digest. | [release] |
| k3d can create a registry with the cluster (`registries.create`) and reads a k3s `registries.yaml`. | [doc] k3d `registries.md` |
| k3s itself needs about 1.6 GB (measured on v1.26.5). | [agent-benchmark-low-memory](agent-benchmark-low-memory.md) |

### kind against k3s

| Point | kind | k3d (k3s in Docker) | host k3s |
|---|---|---|---|
| Kubernetes | upstream kubeadm, like EKS | k3s with Traefik, servicelb, local-path, flannel. Disable them for Envoy. | same as k3d, and it already runs agent-ops |
| Same in CI | yes, `helm/kind-action` | possible, not the Flux example | no |
| Reset per run | `kind delete cluster`, then create | same | no, shared |
| Registry | a script and a `kind-registry` container | built in | `registries.yaml` |
| Memory | not measured | about 1.6 GB for k3s | already paid |
| Karpenter KWOK | not tested | measured | measured on k3d |

Verdict: **kind.** It matches the CI job, it is upstream Kubernetes like EKS, and you pin the node image by digest. k3d is the second choice for its built-in registry and lower memory. Do not use the host k3s: an add-on preview needs CRDs, webhooks and cluster RBAC, and must not share the agent-ops cluster. [inference]

### How the sandbox reaches it

| Path | Sandbox writes | Host handoff | Risk |
|---|---|---|---|
| **A. Pull (recommended).** The agent pushes `ghcr.io/raghav19/gpu-inference/<name>:preview`. A `sync/local-kind/` OCIRepository follows the tag with a short interval. The agent waits with `kubectl wait --for=condition=ready` and reads `flux get`, events and logs. | none | create kind, `flux install`, apply `sync/local-kind/`, a GHCR read token in the cluster, a read-only ServiceAccount token, the CA, and a proxy name for the API | a pushed artifact runs with the rights of kustomize-controller in a cluster that holds no secret. The agent cannot force a sync (`flux reconcile` is a `PATCH`). |
| B. Write. The proxy allows all methods to the kind API, with a cluster-admin token. | yes | as A, plus a proxy rule | cluster-admin on a privileged node container can reach the host. Keep it out. |

Name and address for path A [inference]: connect the proxy to the `kind` network (`docker network connect kind sandbox-proxy-1`), and use the server `https://<cluster>-control-plane:6443` of `kind get kubeconfig --internal`. The API stays off the host ports. The deny list already leaves `172.16.0.0/12` open. The proxy needs the kind CA, as `init.sh` does for k3s. This is not tested.

## 6. Agent-loop wiring

Each prek hook runs in four places: `prek-on-edit.sh` (PostToolUse), `prek-on-stop.sh` (Stop, SubagentStop), the commit, and the `checks` workflow. `deny-delete.sh` already denies the `kubectl` and `flux` deletes. [repo] `.devcontainer/configs/managed-settings.json`, `code/gpu-inference/AGENTS.md`

### Async hooks for the live result

A Claude Code hook can wait for the Flux result in the background and wake the agent on a failure. Read on 2026-12-15.

| Claim | Source |
|---|---|
| `asyncRewake: true` runs a command hook "in the background and wakes Claude on exit code 2". Claude Code shows the stderr of the hook to Claude, or the stdout when stderr is empty. | [doc] https://code.claude.com/docs/en/hooks.md "Command hook fields" |
| "Claude Code still enforces `timeout` on a hook you run with `asyncRewake`." It does not enforce `timeout` on a plain `async` hook. The default `timeout` of a command hook is 600 seconds. | [doc] hooks.md "Configure an async hook", "Timeouts" |
| An `asyncRewake` hook that exits with code 2 "wakes an idle session immediately". | [doc] hooks.md "Limitations" |
| "Each execution creates a separate background process." So two pushes start two waits. | [doc] hooks.md "Limitations" |
| In `-p` mode, Claude Code kills an async hook that still runs at teardown. | [doc] hooks.md "Configure an async hook" |
| An async hook cannot block or deny. `decision`, `permissionDecision` and `continue` have no effect. | [doc] hooks.md "Run hooks in the background" |

### Storage on kind

| Claim | Source |
|---|---|
| The default StorageClass of kind is `standard`, with the provisioner `rancher.io/local-path`, `volumeBindingMode: WaitForFirstConsumer` and `reclaimPolicy: Delete`. The class does not set `allowVolumeExpansion`. A volume is a folder under `/var/local-path-provisioner` on one node. | [src] kind `pkg/build/nodeimage/const_storage.go` at `main` (blob `1c5fea2`) |
| So a PVC binds and keeps its data through a pod restart on kind. A PVC resize does not work on kind. | [inference] |

## Recommendation for this repo

Ranked within each phase.

**Edit and commit (prek hooks, offline):**

1. `flux-schema validate` on each `addons/*`, `apps/*` and `sync/*` folder, with `--envsubst-file` and `--skip-file` for `kind: Component`. Locations in order: a repo folder of schemas from `flux schema extract crd` of the pinned charts (it covers Envoy AI Gateway), then the versioned Kubernetes and Flux URLs. Do not use `ecosystem` in a hook: it changes each day.
2. `flux migrate -f <folder>` plus `git diff --exit-code`, as the Flux example does.
3. trivy with `--misconfig-scanners=kubernetes --exit-code 1`, the same offline flags and `.trivyignore` as the Terraform hook. The sandbox has trivy now. kube-linter is the alternative with an upstream hook. Do not add both.
4. Later, and only when the owner writes a spec: a Chainsaw assertion tree per component on the rendered manifest.

**CI (PR):**

1. The same prek hooks (already the case through `checks`).
2. Render each changed component with `value-injector`, then flux-schema on the rendered output. Post the diff with the existing `diff` recipe or `flate diff` ([manifest-diff-ci](manifest-diff-ci.md)).
3. An e2e job on kind, as the Flux example: install Flux, apply the `preview` sync, `kubectl wait` each Kustomization, then a `curl` to the simulator through the gateway. Run it on the PR before merge (owner rule: test a workflow before merge).

**Live, before the PR (pull path A):**

1. The agent pushes the preview tag. Each Kustomization of `sync/local-kind/` has `wait: true`, `timeout`, and `healthCheckExprs` for Karpenter, KEDA and the InferencePool.
2. The agent runs `kubectl wait kustomization --all -n flux-system --for=condition=ready --timeout=10m`. On failure it reads `flux get all -A`, events and controller logs.
3. Optional: Chainsaw assert-only tests on the live objects, in existing namespaces.

**After merge (EKS):** ADR 0015 plans a `flux` job in the `up` workflow. It waits until each Kustomization of `sync/<region>/` is Ready. Keep it.

## Open decisions for the owner

1. Schemas: commit the extracted CRD schemas, or let the hook read the network. The first is offline and pinned, but needs a refresh at each chart bump. The second pins only the minors, and the CRDs float.
2. A spec for Kubernetes: a Chainsaw file per component, or no spec and the rendered diff alone. The Terraform rule "no custom deep code" holds for both.
3. trivy or kube-linter for the lint hook.
4. kind or k3d for the preview cluster, and how much RAM the host can give it.
5. Path A needs host setup: the kind cluster, Flux, a GHCR read token, a read token for the agent, the CA and the proxy network. Who runs `kind create` and the reset: a `just` recipe on the host.
6. vLLM in the preview: `llm-d-inference-sim`, or skip the inference path.

## Gaps

- No host blocked a request. `schemas.fluxoperator.dev/` and `/cli` are single-page apps, so WebFetch read only the title. I read the facts from the source of the site in `controlplaneio-fluxcd/schema-catalog` instead.
- I ran no cluster. `flux diff`, `kubectl wait` through the proxy, the kind network attach, the kind CA in the proxy, and Karpenter KWOK on kind are not tested.
- kubeconform, kube-linter, Kyverno, Polaris, Pluto, Chainsaw, dyff, kind and k3d are not installed. I did not run them.
- I did not check that a `v0.18.1` tag URL of the default catalog pins the schemas.
- kind memory is not measured. No kind doc gives a number.
- `chainsaw assert -r` on a rendered Kubernetes manifest comes from the opentofu note and the docs. I did not run it on a manifest.
