# Diagrams

| File | Use |
|---|---|
| `agent-ops.drawio` | The source of the picture in [design.md](../design.md). It shows the k3s cluster as one container. Inside it, Flux is in the center, the workloads are on the right, and the agent with its Postgres and the MCP server is below. Git and the chart repositories are outside on the left. The services that the agent calls are outside on the right. |
| `agent-ops.svg`, `agent-ops.png` | The same picture as images. A script drew them from the same coordinates as the `.drawio` file. The PNG is 2x with a white background. |
