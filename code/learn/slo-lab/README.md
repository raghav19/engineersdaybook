# SLO lab

Write the SLIs, the error budget and the burn-rate alerts of a real service by hand. Then break the service and watch them react.

One command makes a local k3s cluster in Docker. It has Traefik, Prometheus, Grafana, the Bookinfo app and a load of 1 request each second. [`lab/kustomization.yaml`](lab/kustomization.yaml) declares all of it. Traefik, Bookinfo and the load script come from [`code/agent-ops`](../../agent-ops/README.md).

## Start

1. Install `docker`, `k3d`, `kubectl`, `helm`, `yq` and `just` on the host.
2. In this folder, run:

   ```sh
   just up
   ```

   It makes its own cluster `slo-lab` and keeps your current `kubectl` context. The first tries print errors such as `no matches for kind`. This is normal: the types do not exist yet, and the recipe tries again.
3. Follow the `NOTES` that `just up` prints at the end. `just notes` prints them again. One command adds the names to `/etc/hosts` on the machine with the browser. Then open Prometheus on <http://prometheus.slo-lab.test:8080> and Grafana on <http://grafana.slo-lab.test:8080>.
4. Open [lesson 1](lessons/0001-availability-sli.html) in a browser.

When the host has no browser, open the lessons from a clone on your laptop.

Traefik serves both UIs on port 8080 of the Tailscale address, or of `127.0.0.1` when the host has no Tailscale. They have no login, so keep the port off the public address.

## The loop

| Step | Command |
|---|---|
| Write the rules of lesson N | edit `rules/N-*.yaml` |
| Check them, without the cluster | `just test N` |
| Load them into Prometheus | `just apply N` |

Every check fails until you write the rules. The repo has no solution. Ask for a hint with `/teach`.

## The lessons

| Lesson | You write | Time |
|---|---|---|
| [1. The availability SLI](lessons/0001-availability-sli.html) | 4 rules | 20 min |
| [2. The error budget and the burn rate](lessons/0002-error-budget-and-burn-rate.html) | 6 rules | 15 min |
| [3. Break it: burn-rate alerts](lessons/0003-burn-rate-alerts.html) | 2 alerts | 35 min |
| [4. The latency SLI and the dashboard](lessons/0004-latency-and-dashboard.html) | 3 rules, 4 panels | 30 min |

The SLOs are 99 % availability and 95 % latency (300 ms or less). Both have a window of 1 day.

## No data

If `traefik_service_requests_total` is empty, check the path from the load to Prometheus:

1. The load runs: `kubectl --context k3d-slo-lab -n bookinfo get pods`.
2. Traefik has the route: `kubectl --context k3d-slo-lab -n bookinfo get httproute productpage -o yaml`. The status has `Accepted` with the value `True`.
3. Prometheus reads Traefik: the target `traefik` is `UP` on <http://prometheus.slo-lab.test:8080/targets>.

## Stop

- Pause: `k3d cluster stop slo-lab`. Continue: `k3d cluster start slo-lab`.
- Remove the cluster and its data: `k3d cluster delete slo-lab`. Your rule files stay.

## Background

The [handoff of the concept session](docs/handoff/slo-lab-2026-12-25.md) has the worked numbers and the decisions behind this lab.
