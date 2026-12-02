# Notes

- The owner learns by typing the config or query. Give a done check, not the answer. Give a hint when asked.
- The lessons use the Traefik route `prometheus.agent-ops.test` (PR 486). The port-forward is the fallback.
- The sandbox and the host have no browser. Push the branch. The owner opens the HTML on a laptop.
- The author did not run the queries on a live cluster. The sandbox has no cluster. The checks use the shape of the result.
- Unverified: the live port and the labels of the Traefik metrics. Also unverified: the Traefik scrape. It is step 2 of the handoff exercise.
- No glossary and no learning record yet. Add them after the owner shows understanding.
- Text style: ASD-STE100. Short sentences. One action in each sentence.
- The owner learns best from a use case first. Give a question about the app, then the type, then the query. Use pictures from real life. Give a worked query when the concept is new.
- Build with the real services of the cluster. Add one panel and one idea at a time. Show the result in a graph. The owner rejected lessons that only list terms and small queries.
- The owner wants a golden-signals table that grows with each lesson (`reference/golden-signals.html`), more solved examples, and an incident drill at the end of each lesson. The sandbox has no cluster, so each query gets a link that runs it on the laptop.
- The sandbox proxy refuses `sre.google`. Treat the golden-signals wording as not checked until the owner approves that host.
