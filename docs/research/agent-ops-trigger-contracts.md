# What the triggers of agent-ops send

Question: Which fields do an Alertmanager webhook and a Flux event carry, and can the agent group them by a stable key? Which facts of `code/agent-ops/docs/design.md` are not checked yet?

Source: the Alertmanager `docs/configuration.md` at `main` (section `webhook_config`), and the Flux notification events page. Research date: 2026-12-01. Local repo state: `main` at `84bb17d`.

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

## Gaps

Each gap is an open item of the design.

- **The Flux group key of a HelmRelease event.** The design reads the commit from the Kustomization that owns the release. No test checks that the event or the owner gives the commit. Step 9 of the bring-up (the rehearsal of scenario 1) records a real event. UNVERIFIED
- **`startsAt` of a re-fired alert.** The design builds the thread id `groupKey@startsAt`. It needs a new `startsAt` when a resolved alert fires again. The doc page does not say this. UNVERIFIED
- **Grouping in scenario 2.** The hypothesis is that the alert rule fires one alert for each source workload, and `group_by` merges them into one webhook. No rule exists yet. UNVERIFIED
- **The second break of scenario 3.** The scenario needs one commit that breaks two objects. The second break is not chosen. Check it with `helm template` or `kustomize build` before you show the scenario. UNVERIFIED
- **The window of 60 s.** A failed Helm upgrade can emit its event after a timeout that is longer than the window. The agent then drops the late event as a duplicate. The timeout is not measured. UNVERIFIED
- **The cap of 3.** The value is a starting point. It is not tested against the Claude rate limit. UNVERIFIED
- **The text of the Flux 2.10 condition for the failing HelmRelease.** It is not read from a cluster. UNVERIFIED
- **The Istio `reporter` label that sees the 503 of scenario 2.** The hypothesis is `source`. UNVERIFIED
