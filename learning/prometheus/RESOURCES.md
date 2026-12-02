# Prometheus metrics Resources

## Knowledge

- [Prometheus docs: Metric types](https://prometheus.io/docs/concepts/metric_types/)
  Defines counter, gauge, histogram and summary, and native histograms. Use for: what each type is and what series it exposes.
- [Prometheus docs: Histograms and summaries](https://prometheus.io/docs/practices/histograms/)
  The official comparison, the quantile error rule and the Apdex example. Use for: choosing histogram or summary, and bucket boundaries.
- [Prometheus docs: Query functions](https://prometheus.io/docs/prometheus/latest/querying/functions/)
  `rate`, `irate`, `increase`, `histogram_quantile`, `delta`. Use for: which function fits which type.
- [Prometheus docs: Querying basics](https://prometheus.io/docs/prometheus/latest/querying/basics/)
  Instant vectors, range vectors, label matchers, lookback. Use for: reading and writing selectors.
- [Prometheus docs: Metric and label naming](https://prometheus.io/docs/practices/naming/)
  `_total`, unit suffixes, label cardinality. Use for: reading a metric name and spotting its type.
- [Prometheus docs: Exposition formats](https://prometheus.io/docs/instrumenting/exposition_formats/)
  The text format with `# TYPE` lines. Use for: reading `/metrics` by hand.
- [Prometheus docs: Jobs and instances](https://prometheus.io/docs/concepts/jobs_instances/)
  The `up` series. Use for: target health.
- [Traefik docs: Metrics reference](https://doc.traefik.io/traefik/reference/install-configuration/observability/metrics/)
  Names, types and labels of the Traefik metrics, and the default buckets. Use for: the Bookinfo exercises.

The sandbox blocks `prometheus.io`. The facts came from the same pages in the source repos `prometheus/docs` and `prometheus/prometheus`, read on `raw.githubusercontent.com`. Metric facts for `prometheus_http_*`, `go_*` and `node_cpu_seconds_total` came from the source code of Prometheus, `client_golang` and `node_exporter`.

## Wisdom (Communities)

- [Prometheus community page](https://prometheus.io/community/)
  Official mailing lists and chat of the project. Use for: questions that the docs do not answer.

## Gaps

- No source read yet for Grafana panels. Grafana is off in this setup.
- No source read yet for alert rules. The next session needs them.
