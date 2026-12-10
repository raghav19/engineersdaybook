# Diagrams

| File | Use |
|---|---|
| `gpu-inference.drawio` | The full view of the lab. Open it in draw.io: each page is a tab. Pages: `architecture` ([the README](../../README.md), [the design doc](../design.md)), `vpc` ([the network doc](../network.md)), `request-flow` ([the concepts doc](../concepts.md)), `start-paths`, `keda-scaling` and `gitops-flow` (the design doc), `token-limit` ([the front door doc](../front-door.md#token-limits)). `request-flow` is also the picture of [the front door doc](../front-door.md). |
| `days.drawio` | The 5 day pages of [the plan](../plan.md), `day-1` to `day-5`. Each page is the `architecture` page: the parts of that day in colour, the parts of earlier days grey, later parts not shown. |
| `<page name>.svg`, `<page name>.png` | Each page as images. `just diagram-export <file>` makes them with the draw.io CLI. The workflow `drawio-export` runs it after each push that changes a `.drawio` file, because `resvg` does not draw the HTML labels of a draw.io SVG. |
