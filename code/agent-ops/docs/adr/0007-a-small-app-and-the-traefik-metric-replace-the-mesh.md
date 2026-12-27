---
status: accepted
---

# A small app and the Traefik metric replace the mesh

Scenario 2 needs an app and a metric that sees a run-time fault. The first design copied Istio, Kiali and the Online Boutique for this. That stack is large, and the demo must run on a laptop.

## Decision

- The demo app is Bookinfo, deployed without a mesh. It has 4 Deployments: `productpage`, `details`, `reviews-v2` and `ratings`.
- A patch deletes `reviews-v1` and `reviews-v3`. `reviews-v2` serves the Service `reviews`, and it calls `ratings`.
- All services stay in one namespace under their original names, so they find each other by their short names.
- A k6 load test sends one request each second through Traefik. The k6 Operator runs it from a `TestRun`.
- Prometheus scrapes the metrics port of Traefik. The 5xx alert reads this counter.
- The break of scenario 2 adds a wrong `targetPort` to the Service `productpage`.

## Considered options

- **Istio with the Online Boutique.** The sidecars give metrics for each service, but the stack is large. The 12 Boutique Deployments request 1368 Mi of memory.
- **One small app such as podinfo.** It is light, but it shows no calls between services.
- **A trimmed Online Boutique.** The frontend needs most services. Its behavior with missing services is not known.
- **A break on `reviews` or `details`.** `productpage` answers 200 when they fail, so the edge sees no 5xx.
- **A busybox loop in a Deployment.** This was the first choice. It sends the same traffic, but it has no test script, no k6 metrics and no run state.

## Consequences

- No request reaches a pod with a wrong `targetPort`. Only the edge sees the fault, so the metric must come from Traefik and not from the app.
- The metrics port of the k3s Traefik is not checked. The research note `agent-ops-trigger-contracts.md` lists this item.
- The images come from `docker.io/istio`. The cluster needs access to it. Istio [closed `registry.istio.io/release`](https://istio.io/latest/blog/2026/retirement-of-gcr.io-follow-up/) on 2026-12-16.
