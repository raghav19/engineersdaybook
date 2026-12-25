# SLI and SLO resources

## Knowledge

- [SRE Workbook, chapter 2: Implementing SLOs](https://sre.google/workbook/implementing-slos/)
  The SLI as good events / total events, and the error budget. Use for: lessons 1, 2 and 6.
- [SRE Workbook, chapter 5: Alerting on SLOs](https://sre.google/workbook/alerting-on-slos/)
  Six ways to alert, from simple to multiwindow burn rates. Use for: lessons 3 and 6. Its low-traffic example says a burn rate of 1,000, but its own numbers give 100.
- [SRE Workbook: Example error budget policy](https://sre.google/workbook/error-budget-policy/)
  What a team stops when the budget is gone. Use for: lesson 6.
- [SRE Workbook: Example SLO document](https://sre.google/workbook/slo-document/)
  A finished page to compare with. Use for: lesson 6, after you write your own.
- [SRE book, chapter 4: Service Level Objectives](https://sre.google/sre-book/service-level-objectives/)
  The definitions of SLI, SLO and SLA. Use for: the words.
- [Prometheus: Recording rules](https://prometheus.io/docs/practices/rules/)
  Names of rules, and how to add up a ratio. Use for: lessons 1 and 2.
- [Prometheus: Unit testing for rules](https://prometheus.io/docs/prometheus/latest/configuration/unit_testing_rules/)
  The format of `tests/`. Use for: your own test cases.
- [Prometheus: Query functions](https://prometheus.io/docs/prometheus/latest/querying/functions/)
  `rate`, `increase`, `vector`, `absent` and the `_over_time` family. Use for: all lessons.
- [Prometheus: Histograms and summaries](https://prometheus.io/docs/practices/histograms/)
  The 300 ms SLO as a bucket query. Use for: lesson 4.
- [Prometheus: Multi-target exporter](https://prometheus.io/docs/guides/multi-target-exporter/)
  How Prometheus uses the blackbox exporter. Use for: lesson 5.
- [Prometheus: Alerting](https://prometheus.io/docs/practices/alerting/)
  What deserves a page, and how to monitor the monitoring. Use for: lessons 5 and 6.
- [Traefik: Metrics](https://doc.traefik.io/traefik/reference/install-configuration/observability/metrics/)
  Metric names, labels and default buckets. Use for: lessons 1 and 4.

## Wisdom (Communities)

- [Prometheus community](https://prometheus.io/community/)
  The mailing lists and the chat of the project. Use for: a review of your rules.
