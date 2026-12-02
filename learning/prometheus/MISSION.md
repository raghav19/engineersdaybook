# Mission: Prometheus metrics

## Why
The agent-ops platform runs Prometheus, and the owner must write the Traefik scrape, the 5xx query and the alert rule. The owner wants to know which metric type to use, what each type gives, and how a dashboard panel uses it. The owner learns by doing on the live cluster, with the k6 load test as the traffic source.

## Success looks like
- Name the type of a metric from its `# TYPE` line, and say what series it exposes.
- Pick `rate()`, `histogram_quantile()` or a plain selector for a given type, and say why.
- Write the 5xx-ratio and p95 queries for Bookinfo through Traefik without help.
- Predict how a traffic burst looks in a graph before the owner runs it.

## Constraints
- One session of about 1 hour, split into three lessons of about 20 minutes.
- Every exercise runs on the owner's k3s cluster. The owner types each query. The agent gives a hint when asked, not the answer.
- Grafana is off (`grafana.enabled: false`). The Prometheus Graph tab is the dashboard.
- The sandbox has no browser. The owner opens the HTML on a laptop.

## Out of scope
- Alert rules and Alertmanager routing. The next session covers them.
- Writing exporters or client-library instrumentation.
- Long-term storage and federation.
