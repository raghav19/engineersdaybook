# The payloads of the agent-ops triggers, from the source code

Question: What does the agent get for scenario 1 (a failed cert-manager upgrade) and scenario 2 (a wrong `targetPort` on `productpage`)? Which HTTP code does Traefik count in scenario 2?

Source: read on 2026-12-25. helm-controller at commit `315d61ca2f40` (`internal/reconcile/upgrade.go`, `internal/reconcile/release.go`). fluxcd/pkg at commit `2af20814330b` (`apis/event/v1beta1/event.go`, `git/git.go`). The notification-controller doc `docs/spec/v1beta3/events.md` at `main`. Traefik branch `v3.5` at commit `bb10b9df9172` (`pkg/proxy/httputil/proxy.go`, `pkg/server/service/loadbalancer/wrr/wrr.go`). The repo files are at `main` `fd7206fb`.

Evidence tags: **[source]** is the code of the project. **[doc]** is an official doc page. **[repo]** is a file of this repo. **[inference]** is my own conclusion. **UNVERIFIED** means that no source or run checks the claim.

Related: [agent-ops-trigger-contracts](agent-ops-trigger-contracts.md): this note closes its gap "the Flux group key of a HelmRelease event", and corrects the revision format of its finding 5.

## Answer

- **A HelmRelease event carries no Git commit.** The metadata has the chart version, not the commit. The agent reads the commit from the Kustomization that owns the HelmRelease.
- **A Kustomization event carries the commit** in the format `main@sha1:<hash>`. The doc example shows the older format `main/<hash>`.
- **Scenario 2 gives a 502, not a 503.** Traefik answers 502 when the connection to the pod fails. It answers 503 only when the Service has no server.

## Findings

1. **The fields of a Flux event** are `involvedObject`, `severity`, `timestamp`, `message`, `reason`, `metadata`, `reportingController` and `reportingInstance`. [source] `apis/event/v1beta1/event.go`
2. **A failed Helm upgrade sends the reason `UpgradeFailed`.** The message format is `Helm upgrade failed for release %s/%s with chart %s@%s: %s`. When Helm has logs, the message adds `Last Helm logs:` and the logs. [source] `upgrade.go` `fmtUpgradeFailure`, `release.go` `eventMessageWithLog`
3. **The metadata keys of that event** have the prefix `helm.toolkit.fluxcd.io/`: `revision` (the chart version), `token` (a digest of the values), `app-version` and `oci-digest`. [source] `release.go` `eventMeta`, `addAppVersion`, `addOCIDigest`
4. **The cert-manager chart comes from OCI.** The HelmRepository `jetstack` has `type: oci`, so the event can carry `oci-digest`. [repo] `code/agent-ops/platform/addons/cert-manager/cert-manager.yaml`. [inference] for the key
5. **A Flux Git revision is `<branch>@sha1:<hash>`.** `Commit.String()` returns `<short ref>@<digest>`, and `Hash.Digest()` returns `sha1:<hash>`. [source] `git/git.go`
6. **The doc example uses the older format.** It shows `"kustomize.toolkit.fluxcd.io/revision": "main/731f7ea..."`, with the timestamp `2022-10-28`. [doc] `docs/spec/v1beta3/events.md`
7. **Traefik maps a network error to 502.** `ComputeStatusCode` returns 502 for `io.EOF` and for each `net.Error` that is not a timeout. A timeout gives 504. [source] `proxy.go`
8. **Traefik answers 503 only when the load balancer has no server.** The text is `no available server`. [source] `wrr.go`
9. **A wrong `targetPort` keeps the server in the load balancer.** The pods stay Ready, so the EndpointSlice keeps the pod IP with the wrong port. The connection then fails with "connection refused", a `net.Error`, so Traefik answers 502. [inference] from findings 7 and 8
10. **The Traefik series have no `namespace` label.** The scrape job `traefik` has no relabel rule for the namespace. [repo] `code/agent-ops/platform/addons/observability/kube-prometheus-stack.yaml`

## Gaps

- **The text of the schema error in scenario 1.** The part after the colon in finding 2 comes from Helm. No run shows it. UNVERIFIED
- **The `service` label of the Bookinfo route.** Traefik names its service from the HTTPRoute of the Gateway API provider. No run shows the name. UNVERIFIED
- **The `groupKey` text.** Alertmanager builds it from the route. No route for the receiver `agent` exists on `main` yet. UNVERIFIED
- **The version of Traefik in k3s v1.37.1.** This note reads the `v3.5` branch. The packaged version is not checked. UNVERIFIED
