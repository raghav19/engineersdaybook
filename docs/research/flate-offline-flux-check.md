# Check agent-written Flux manifests before the pull request

Question: What can check the Kubernetes and Flux manifests that an agent writes, offline and before the pull request? Does `flate` render a Flux tree with HelmReleases and compare it with `main`? What form can an approved spec of a Kubernetes add-on have?

Source: spikes on the host on 2026-12-26 and 2026-12-27, on scratch copies of `code/agent-ops/` at commit `4ad1fd1d`. Tools: flate 0.8.3, flux-schema 0.18.1, trivy 0.77.0, kustomize 5.8.3, flux 2.10.2, Chainsaw 0.2.15. No command ran against a cluster. Web pages, read on 2026-12-26:

- [Specs = Tests](https://dev.to/htekdev/specs-tests-why-spec-driven-terraform-starts-with-tests-not-documents-2p7p)
- [The Rendered Manifests Pattern](https://akuity.io/blog/the-rendered-manifests-pattern)
- [helm-unittest README](https://github.com/helm-unittest/helm-unittest) and [DOCUMENT.md](https://raw.githubusercontent.com/helm-unittest/helm-unittest/main/DOCUMENT.md)
- Slides: [GitOps Without You Writing YAML](https://speakerdeck.com/stefanprodan/stefanprodan-kubecon-na-2026)

Evidence tags: **[spike]** a command on a scratch copy. **[doc]** a page above. **[repo]** a file or a pull request of this repo. **[inference]** a conclusion that no source states.

## Answer

1. **`flate test all` renders the full `platform/` tree of `agent-ops` offline, with its HelmReleases.** All 20 Flux objects passed in 2.0 s with a warm cache. The charts come from the network on the first run. [spike]
2. **`flate diff all --base main` shows what a branch changes in the cluster.** It works on the Flux source tree, so `agent-ops` needs no committed `rendered.yaml`. A diff with changes also exits 0, so the diff is for review and is not a gate. [spike]
3. **Neither one finds a manifest that is valid but wrong.** A route to a service that does not exist passes. Only a request through the gateway finds it. [spike] [inference]
4. **The schema check passes on the full render, and trivy does not.** Most findings of trivy come from upstream charts and from Bookinfo. [spike] [inference]

## What each check found

The hooks of `code/agent-ops/prek.toml` are `flux-schema-check` and `trivy-check`. Both read the files in Git. They do not render a chart. [repo]

| Change on a scratch copy | Hooks of today | `flate test all` | `flate diff all --base main` |
|---|---|---|---|
| A field name with a spelling error | fails | not run | not run |
| HTTPRoute to a service and a port that do not exist | passes | passes | shows it |
| MCP server with `read_only: false`, and `secrets` in its ClusterRole | passes | passes | shows it |
| Flux Kustomization with a `path` that does not exist | passes | fails | fails |
| cert-manager chart `v1.21.0` with the key `targetPort` | not run | fails: `additional properties 'targetPort' not allowed` | not run |

All rows are [spike].

`flate diff` ignores some metadata by default: `helm.sh/chart`, `checksum/`, `app.kubernetes.io/version` and `chart`. `flate` leaves out each `Secret` and each `CustomResourceDefinition` by default (`--skip-kinds`). [spike]

## The checks on the full render

`flate build all` wrote 209 objects. [spike]

| Check | Result |
|---|---|
| `flux-schema validate`, `default` and `ecosystem`, without the k6 `TestRun` | 208 valid, 0 invalid, 1 skipped |
| `trivy config`, no ignore file | 205 findings: 19 critical, 25 high, 57 medium, 104 low |

## An approved spec before the code

No page that we read writes the expected Kubernetes objects first and then compares generated code with them. Two pages come near. "Specs = Tests" writes assertions before the Terraform code. helm-unittest has one assertion for each field of a rendered chart. [doc]

A spike tested a partial `spec.yaml` for the MCP add-on. It holds each object, with only the decided fields. The check applies the spec to the render as a Kustomize patch. The result must be the same as the render, and the list of objects must be the same.

| Change | Result |
|---|---|
| The code meets the spec | passes |
| 3 replicas in place of 1 | fails, and shows both values |
| `secrets` in the ClusterRole | fails |
| `read_only = false` | fails |
| One more object, an Ingress | fails |
| A pod annotation that the spec does not have | passes. This is the gap. |

All rows are [spike]. The spec for one add-on had 165 lines, and most of them were the ClusterRole. The owner chose the cluster test in place of a spec: `docs/handoff/k8s-cluster-test-loop-2026-12-27.md`.

## An artifact that matches the code

`flux push artifact --reproducible` gave the same digest for two pushes of the same render. `flux diff artifact` exits 0 when a local folder has the content of the artifact, and 1 when it does not. It does not show the difference. The test used a registry on the loopback address. [spike]

## Not checked

- `flate` in the agent sandbox. The proxy must allow each chart host. `kedacore.github.io` gave a `403` on 2026-12-16 (#724).
- `flate` on `code/gpu-inference/`. It has no manifests yet.
- The run time of `flate` with an empty cache.
