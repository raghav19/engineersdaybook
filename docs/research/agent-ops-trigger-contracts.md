# What the triggers of agent-ops send

Question: Which fields do an Alertmanager webhook and a Flux event carry, and can the agent group them by a stable key? Which facts of `code/agent-ops/docs/design.md` are not checked yet?

Source: the Alertmanager `docs/configuration.md` at `main` (section `webhook_config`), the Flux notification events page, and the Bookinfo and Online Boutique manifests. Research date: 2026-12-01. Local repo state: `main` at `84bb17d`.

Related: [agent-ops-trigger-payloads](agent-ops-trigger-payloads.md): closes the gap of the HelmRelease group key (the event has no commit) and corrects finding 5 (the revision is `main@sha1:<hash>`).

Evidence tags: **[doc]** is an official doc page. **[repo]** is a file of this repo. **[inference]** is my own conclusion. **UNVERIFIED** means that no source or test checks the claim.

The proxy of the sandbox refused `prometheus.io`. I read the same page from its GitHub source at `raw.githubusercontent.com`. The host `prometheus.io` would check the page text.

## Verdict

Both triggers carry a stable group key. Alertmanager gives `groupKey`. A Flux Kustomization event gives the Git revision. The key of a HelmRelease event is not checked.

## Findings

1. **The webhook has a `groupKey`.** The payload fields are `version`, `groupKey`, `truncatedAlerts`, `status`, `receiver`, `groupLabels`, `commonLabels`, `commonAnnotations`, `externalURL`, `notification_reason` and `alerts`. The page says `groupKey` is a "key identifying the group of alerts (e.g. to deduplicate)". [doc] https://raw.githubusercontent.com/prometheus/alertmanager/main/docs/configuration.md
2. **Each alert has `startsAt` and `fingerprint`.** The fields of an alert are `status`, `labels`, `annotations`, `startsAt`, `endsAt`, `generatorURL` and `fingerprint`. [doc] same page
3. **The route groups the alerts.** The receiver `agent` uses `group_by: [alertname, namespace]` and `repeat_interval: 1h`. [repo] `code/agent-ops/platform/addons/observability/alertmanager.yaml` on the branch `agent-ops-demo`
4. **A Flux event has these fields:** `involvedObject` (`apiVersion`, `kind`, `name`, `namespace`, `uid`), `metadata`, `severity`, `reason`, `message`, `reportingController` and `timestamp`. [doc] https://fluxcd.io/flux/components/notification/events/
5. **A Kustomization event names the revision.** The example has the metadata key `kustomize.toolkit.fluxcd.io/revision` with the value `main/731f7eaddfb6af01cb2173e18f0f75b0ba780ef1`. The page does not say that the part after `main/` is a Git commit. The format of a 40-character hex string matches a commit hash. [doc] same page. [inference] for the commit
6. **The page has no HelmRelease example.** It does not list the metadata keys of a HelmRelease event. UNVERIFIED
7. **The Bookinfo manifest has 4 Services and 6 Deployments.** The Services `details`, `ratings`, `reviews` and `productpage` use port 9080 and set no `targetPort`. No Deployment sets a resource request. `productpage` has `prometheus.io` scrape annotations for port 9080. [doc] https://github.com/istio/istio/blob/190ae921b848ec010b8be4457533837ed8fce258/samples/bookinfo/platform/kube/bookinfo.yaml
8. **The Online Boutique manifest has 12 Deployments.** Their memory requests add up to 1368 Mi and their limits to 2286 Mi. I summed the values with a script. [doc] https://raw.githubusercontent.com/GoogleCloudPlatform/microservices-demo/5b608cb1dfe317d05e4f1bb8c99b7618452fde87/release/kubernetes-manifests.yaml

## Gaps

Each gap is an open item of the design.

- **The Flux group key of a HelmRelease event.** The design reads the commit from the Kustomization that owns the release. No test checks that the event or the owner gives the commit. Step 9 of the bring-up (the rehearsal of scenario 1) records a real event. UNVERIFIED
- **`startsAt` of a re-fired alert.** The design builds the thread id `groupKey@startsAt`. It needs a new `startsAt` when a resolved alert fires again. The doc page does not say this. UNVERIFIED
- **Grouping in scenario 2.** The hypothesis is that the alert rule fires one alert for each Traefik service or entrypoint, and `group_by` merges them into one webhook. No rule exists yet. UNVERIFIED
- **The second break of scenario 3.** The scenario needs one commit that breaks two objects. The second break is not chosen. Check it with `helm template` or `kustomize build` before you show the scenario. UNVERIFIED
- **The window of 60 s.** A failed Helm upgrade can emit its event after a timeout that is longer than the window. The agent then drops the late event as a duplicate. The timeout is not measured. UNVERIFIED
- **The cap of 3.** The value is a starting point. It is not tested against the Claude rate limit. UNVERIFIED
- **The text of the Flux 2.10 condition for the failing HelmRelease.** It is not read from a cluster. UNVERIFIED
- **The Traefik metrics.** The Traefik pod of k3s may not expose port 9100. The name and the labels of its 5xx counter are not read. A Service with a wrong `targetPort` should give a 5xx at Traefik, but no run shows it. UNVERIFIED
- **The call chain of Bookinfo.** No run shows that `reviews` calls `ratings` in this cluster. The images come from `registry.istio.io`, and the pull is not tested. UNVERIFIED
