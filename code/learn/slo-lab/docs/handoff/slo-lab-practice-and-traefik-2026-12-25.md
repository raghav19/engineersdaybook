# Handoff: practice queries, the Traefik lesson and the production lesson of the SLO lab

Written: 2026-12-25 19:55 UTC.

**Update, later on 2026-12-25:** next steps 2 to 5 are complete. Lessons 1 to 4 have practice queries, and lessons 5 and 6 exist. Step 1 is still open. Two parts differ from the design below. The probe uses the route of Grafana, because a probe of productpage adds 10 % to the requests of the app. The probe also accepts a 500.

Each claim below was true at that time. The state can have changed since then. Check the branch, `main` and the cluster before you act on them.

## Goal of the next session

The owner asked for this on 2026-12-25. None of it is written yet:

1. Step-by-step queries in each lesson, so that the owner can practice alone.
2. A lesson for the SLI, the SLO and the burn rate of Traefik itself.
3. How a production team handles this.

## State

- Worktree: `/home/agent/engineersdaybook.worktrees/learn-slo-lab`. Branch: `learn/slo-lab`. The lab work ends at commit `fb02ac87`. Only this handoff comes after it. All of it is pushed, and `main` was merged.
- No PR is open. The owner did not ask for one, and first did not want the lab in the repo.
- Lessons 1 to 4 are ready, with stubs in `rules/` and promtool tests in `tests/`. Start with the [README](../../README.md).
- The lessons are also one private page: https://claude.ai/code/artifact/110a967f-e1cf-49f5-8d7b-d2a610d4dc6d. Publish to this same URL.
- The numbers, the alert windows and what the owner knows are in the [first handoff](slo-lab-2026-12-25.md). Its open items about the location and the cluster are closed.

## Not known

- **Did the last `just up` reach `NOTES`?** The owner last pasted `no matches for kind "HTTPRoute"`. This is normal in the first tries. After that, `just up` got a quiet retry line. No result came back.
- **Do the URLs open in the browser of the owner?** The cluster listens on `127.0.0.1:8080`. If the browser is on another machine, the SSH tunnel in `just notes` is necessary.
- **Did the owner start lesson 1?** No rule of the owner is in git.

## Decisions of the owner

- The lab is in `code/learn/`, which is for personal learning.
- The owner writes the rules. Give hints and checks, and keep no solution in the repo.
- The setup is declarative: Kustomize `helmCharts` and a thin `justfile`. `docker` stays the command name, because the host moves to Podman later.
- Traefik and the Gateway API expose the UIs. No port-forward and no Tailscale. Bookinfo comes from the Istio release, but Istio is not installed.
- `just up` ends with `NOTES` that has commands to paste. It prints a short retry line, not long logs.
- The lessons need a URL, not a file to open.

## Proposed design (the owner did not see the detail)

**Practice queries for lessons 1 to 4.** Each query adds one idea. The last step has no answer, only "now you".

| Lesson | Steps before "now you" |
|---|---|
| 1 | raw counter, filter by service, `[2m]` range, `rate`, `sum`, `sum by (code)`, `increase[10m]` |
| 2 | `1 - SLI`, then the allowed and the failed requests as counts |
| 3 | `burn > 14.4` (empty when false), `> bool`, `and` and `or`, `ALERTS` |
| 4 | rate of `_count`, buckets by `le`, `le="0.3"`, average from `_sum / _count`, `histogram_quantile` |

**Lesson 5, Traefik.** The SLI of lesson 1 counts at Traefik. When Traefik is down, that SLI has no data and no alert fires. So something outside Traefik must measure it.

- Add the chart `prometheus-blackbox-exporter` 12.2.0 (app v0.30.0) to `lab/kustomization.yaml`, and a `Probe` (`monitoring.coreos.com/v1`) with the label `release: kube-prometheus-stack`.
- Probe `/productpage` through the Traefik Service in `kube-system`, each 10 seconds. `spec.prober.url` is `address:port` with no scheme.
- The module accepts 200, 502, 503 and 504. The question is "did Traefik answer?", so a Bookinfo failure does not use the budget of Traefik.
- The SLI is `avg_over_time(probe_success[...])`. Proposed SLO: 99.5 % over 1 day, stricter than the 99 % of the app.
- Add `rules/5-traefik.yaml` (a stub) and `tests/5-traefik.yaml`: the SLIs, the budget used, a fast-burn alert and a no-data alert. Use `absent(up{job="traefik"} == 1)`, because `up` goes away with the pod.
- Add recipes that scale Traefik to 0 and back to 1. The UIs are down during that time, because they also go through Traefik. The owner reads the graph after it.
- End with a table. Probe good and service SLI bad: the app. Probe bad and service SLI with no data: Traefik.

**Lesson 6, production.** Reading and decisions, with no new cluster part:

- SLO windows of 4 weeks or 30 days.
- The start numbers of the workbook, as a share of the budget. Page: 2 % in 1 hour and 5 % in 6 hours. Ticket: 10 % in 3 days.
- The error budget policy: when the budget is gone, stop all changes except P0 issues and security fixes. One incident above 20 % of the budget needs a postmortem.
- Who owns the SLO of the app, and who owns the SLO of the platform.
- Probes from outside the cluster, a check of the monitoring itself, and services with low traffic.

Sources, all opened on 2026-12-25: the SRE workbook pages [error budget policy](https://sre.google/workbook/error-budget-policy/), [alerting on SLOs](https://sre.google/workbook/alerting-on-slos/) and [implementing SLOs](https://sre.google/workbook/implementing-slos/). The Prometheus pages [alerting](https://prometheus.io/docs/practices/alerting/), [multi-target exporter](https://prometheus.io/docs/guides/multi-target-exporter/) and [functions](https://prometheus.io/docs/prometheus/latest/querying/functions/). Their text is in `.build/web/*.txt`. The proxy blocks `runbooks.prometheus-operator.dev`, so do not cite it.

## Next steps

1. Ask the owner if `just up` reached `NOTES` and if the URLs open. → verify: the owner sees Prometheus in the browser.
2. Write the practice queries in lessons 1 to 4. → verify: each query gives the described result on a local Traefik and Prometheus.
3. Write lesson 5 with its stub, test, chart, `Probe` and recipes. → verify: the test passes with a reference solution and fails with the stub. The Kustomize render has valid schemas.
4. Write lesson 6. → verify: each number has a source.
5. Update `README.md`, `RESOURCES.md` and `NOTES.md`, publish the page, commit and push. → verify: `git ls-remote` shows the local commit.

## Tools on disk

- `.build/` is in `.gitignore`, and only in this worktree. Delete it at the end.
- `.build/bin/` has Traefik 3.7.13 and blackbox_exporter 0.30.0. Prometheus 3.17.0 with `promtool` is not there. The download stopped after 100 seconds with 81 of 117 MB. Run it in the background with a longer limit.
- `.build/tools/pages.py` makes the four lesson files. Run it in `code/learn/slo-lab/`. **Trap:** `lessons/0001-availability-sli.html` has a later edit by hand (the paragraph about `NOTES`). Copy that edit into `pages.py` first, or edit the HTML files directly.
- `.build/tools/build.py <output file>` makes the one-page version. Add each new lesson to its list `short` and to the text "Lesson N of 4".
- `.build/tools/run.sh <folder>` runs all tests. Set `PT` to the path of `promtool`, and start it with `bash`.
- The reference solution is in `/tmp/agent/claude-1000/-home-agent-engineersdaybook/30ac3513-bcf6-4b24-b12a-f49b43507ccb/scratchpad/sol/`. A restart clears it. It only proves that a test can pass. Never show it to the owner.

## Traps

- The `test` recipe has a fixed list of rule files. Add `5-traefik` to it.
- In a test, write a flat series as `0+0x360`. promtool can read `0x360` as a hexadecimal number.
- With little history, `budget_used` is much too high. The latency SLI is `NaN` in a full outage.
- `just up` stops if the cluster has an old port setting. The owner must then delete the cluster. A hook denies delete commands of the agent, so give the command to the owner.
- `/tmp` has 512 MB. Put large files in `.build/`.
- The sandbox has no Docker and cannot reach the cluster. The agent tested the logic of `just up` only with stand-in commands.

## Deferred

- kube-prometheus-stack 82.16.0 to 96.10.0, for the lab and agent-ops together.
- The move to Podman.
- The SLO-triggered agent of agent-ops (#814, #815). See the first handoff.

## Suggested skills

- `teach`: for each lesson. Its workspace is `code/learn/slo-lab/`.
- `artifact-design`: before you publish the lessons page.
- `asd-ste100`: on all text, before the commit.
- `gitops-knowledge`: if the chart or the `Probe` manifest is not clear. Look up each field in the `flux-schema-catalog` MCP server.
