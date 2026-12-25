# Mission: SLIs and SLOs by hand

## Why

Define, measure and alert on the reliability of a real service, and explain each number to another engineer. The lab is a project to show, and the base for an agent that reacts to an SLO alert.

## Success looks like

- You write an availability SLI and a latency SLI in PromQL, with no example open.
- You say how much error budget an outage used, before you look at the graph.
- You write the fast and the slow burn-rate alert, and you say why each one needs two windows.
- You break the service and tell the story of the incident from one dashboard.

## Constraints

- You write every query and rule. The teacher gives hints and checks, and not the answer.
- Plain Prometheus and Grafana. No Pyrra and no Sloth.
- Everything runs on a local cluster.

## Out of scope

- Incident metrics (MTTD, MTTR, DORA) and postmortems. They get their own session.
- The agent that reacts to the alert. It is in `code/agent-ops`.
