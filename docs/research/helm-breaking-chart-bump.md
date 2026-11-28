# Helm chart bumps that break at upgrade

Question: Which public Helm chart has a real breaking change between two published versions? The break must pass `kustomize build` and `flux-schema validate` in CI. It must fail when helm-controller upgrades the release. The chart must fit one k3s node with Istio.

Research date: 2026-11-28. Local repo state: `main` at `d0c1c53`.

Evidence tags: **[src]** a file at a tag of the chart repo. **[doc]** release notes or docs. **[inference]** my own conclusion. **UNVERIFIED** means I did not read a primary source or did not run the command.

I read every schema, values file and release note below at both tags, from GitHub raw files and the GitHub API. For cert-manager, I also ran `helm template` at both versions and saw the error (see Verify). For the other charts, I did not run Helm. The proxy blocked `charts.jetstack.io`, so I did not check the repo index.

## Verdict

Use cert-manager `v1.20.5` → `v1.21.3`. One minimal values set gives one hard failure. The release notes name it, and the fix is one line. Traefik is the backup.

## 1. cert-manager (chosen) [src] [doc]

- **Chart:** `cert-manager`. HelmRepository `https://charts.jetstack.io` (https). The chart is also published as OCI at `oci://quay.io/jetstack/charts/cert-manager`.
- **Versions:** old `v1.20.5` (2026-10-28), new `v1.21.3` (latest). The cause first appears in `v1.21.0` (2026-07-08). Renovate opens one minor PR.
- **Values at the old version:**

  ```yaml
  crds: {enabled: true}
  prometheus:
    enabled: true          # adds prometheus.io annotations, so the Istio-sample Prometheus scrapes it
    servicemonitor:
      enabled: false       # no prometheus-operator CRDs on this cluster
      targetPort: 9402     # the chart accepts it at v1.20
  ```

- **What breaks:**
  - At `v1.20.0`, `values.schema.json` has `targetPort` at L1399 and `additionalProperties: false` on `prometheus.servicemonitor` at L1311–1312. `values.yaml` L657 has `targetPort: http-metrics`.
  - At `v1.21.0`, `helm-values.prometheus.servicemonitor` is at L1330–1331. It is still `additionalProperties: false`, but `targetPort` and `path` are gone. `prometheus.podmonitor.path` is gone too.
  - Helm validates all the values against the schema, so the key fails even when `enabled: false`.
- **Release note** (`cert-manager/website` `release-notes-1.21.md` L28–32, PR #8952): "The Helm values `prometheus.servicemonitor.targetPort`, `prometheus.servicemonitor.path`, and `prometheus.podmonitor.path` have been removed… Because the Helm values schema uses `additionalProperties: false`, users who still have any of the removed keys… will see a schema validation error on upgrade."
- **Error text** (verified by `helm template` 4.3 on 2026-11-28, see Verify). helm-controller v1.7.2 uses `helm.sh/helm/v4 v4.3.1` [inference], so Flux puts this text inside its upgrade-failed condition:

  ```
  values don't meet the specifications of the schema(s) in the following chart(s):
  cert-manager:
  - at '/prometheus/servicemonitor': additional properties 'targetPort' not allowed
  ```

- **Fix:** delete `prometheus.servicemonitor.targetPort` (and `path` if it is set). The port is now always `http-metrics` and the path is always `/metrics`.
- **Renovate:** the `flux` manager reads a HelmRelease that is linked to a HelmRepository, https or `type: oci` (`renovatebot/renovate` `lib/modules/manager/flux/readme.md`) [doc]. Two conditions apply:
  - The HelmRelease and the HelmRepository must both set `metadata.namespace`.
  - `managerFilePatterns` must be set, because by default the manager only matches `gotk-components.yaml`.
- **Weight:** three small pods (controller, webhook, cainjector), about 100–150 MiB in total. It fits easily. [inference]
- **Not checked:** the 1.21 notes also list two RBAC breaking changes (no default `tokenrequest` Role, and less RBAC for Challenges and Orders). They do not affect the values above. I did not check that cert-manager 1.21 supports Kubernetes 1.37. UNVERIFIED.

### Verify

```
helm template cert-manager oci://quay.io/jetstack/charts/cert-manager --version v1.20.5 -f values.yaml   # renders
helm template cert-manager oci://quay.io/jetstack/charts/cert-manager --version v1.21.3 -f values.yaml   # fails
```

On 2026-11-28, with the values above, `v1.20.5` rendered and `v1.21.3` printed the schema error above. The sandbox proxy blocks `charts.jetstack.io`, so the check used the OCI chart on quay.io. The demo uses the same OCI chart.

Not checked: that the Flux 2.10 helm-controller prints the same text in the HelmRelease condition. UNVERIFIED until the cluster runs it.

## 2. Traefik (backup) [src] [doc]

- **Chart:** `traefik`. HelmRepository `https://traefik.github.io/charts`, or OCI `oci://ghcr.io/traefik/helm/traefik`.
- **Versions:** old `v40.3.0`. The break is in `v41.0.0` (2026-06-16). Renovate opens one major PR to the latest, `v43.0.0` (2026-11-24).
- **Values at the old version:** `logs: {general: {level: DEBUG}, access: {enabled: true}}`. In `values.yaml`, these keys are at L524 (`logs:`), L525 (`general:`) and L577 (`access:`).
- **What breaks:** the root `values.schema.json` has `"additionalProperties": false`. At v41 this is L3283. The v41 schema has no `logs` key, only `log` and `accessLog` (`values.yaml` L529 and L582). The v41 release notes say: "`logs.general` is renamed to `log`… `logs.access` is renamed to `accessLog`" (PR #1887).
- **Expected error** [inference]: `- at '': additional properties 'logs' not allowed`.
- **Fix:** `log: {level: DEBUG}` and `accessLog: {enabled: true}`.
- **Second option for the same kind of break:** at v39.0.9, `providers.kubernetesIngressNginx.enabled: true`. The v40.0.0 notes rename it to `kubernetesIngressNGINX`, and `providers` is `additionalProperties: false`.
- **Costs for the demo:**
  - k3s ships its own Traefik, so you must start k3s with `--disable=traefik`.
  - v40 and v43 also update CRDs, so the HelmRelease needs `install/upgrade.crds: CreateReplace`.
  - The jump from v40 to v43 also includes the v42 and v43 breaking changes. They are about Kubernetes and Proxy version floors and Hub RBAC, not about values. This gives the agent more noise to read through.
  - Traefik is off-theme on an Istio cluster.

## 3. Rejected [src] [doc]

- **Kiali server `v2.18.0` → `v2.19.0`:** a new template check fails when `deployment.namespace` differs from the release namespace. The story is weak. The values must contain an unused `deployment.namespace`. The Istio 1.31.1 samples already run Kiali 2.31, so a start at 2.18 is a downgrade. I found no matching release note.
- **Istio `base`, `istiod`, `gateway`, 1.31.1 → 1.32.0:** the 1.32 upgrade notes cover only runtime behavior (EnvoyFilter RBAC filter name, client-side timeouts, unhealthy endpoints). The `gateway` schema diff only adds `nodePort`, and `istiod` has no schema. There is no hard failure.
- **Online Boutique chart (v0.8.1 → v0.10.7):** the chart has no `values.schema.json`. From v0.9.0 to v0.10.0 the only values change is one `create: false → true` default plus a new `shoppingAssistantService`. From v0.10.0 to v0.10.7 the image repo moved to `us-central1-docker.pkg.dev`, and `securityContext.enable` was added. There is nothing to break.
- **Bookinfo:** I did not find a Helm chart for it. I did not do a full search. UNVERIFIED.
- **Grafana, Loki, Tempo, kube-prometheus-stack, kiali-operator:** not checked.
