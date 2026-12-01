---
status: accepted
---

# One incident is one thread, and a cap limits the diagnoses

One bad commit can break several objects and fire several alerts. One thread for each trigger opens several fix PRs for one cause. These PRs conflict, and each thread runs its own Claude loop.

## Decision

- A collector in front of the graph groups the triggers. One group is one thread and one fix PR.
- Alertmanager groups the alerts with `group_by: [alertname, namespace]`. The thread id is `groupKey@startsAt`, with the earliest `startsAt` of the group.
- For Flux, the collector waits 60 s and groups the events by the Git commit that Flux applied. The thread id is that Git revision.
- `diagnose` reads all failing objects of the group and returns one set of edits.
- A queue limits the graph to 3 parallel `diagnose` runs. The rest wait.

## Considered options

- **One thread for each trigger.** One cause gives several PRs and several Claude loops.
- **Group by the owning Kustomization.** One commit can break two Kustomizations, and this key gives two threads.

## Consequences

- A Flux event that arrives after the PR is open has a known thread id. The agent drops it.
- The collector is in memory. A restart loses the triggers that did not start a thread yet. Flux and Alertmanager send them again.
- The window of 60 s and the cap of 3 are starting values. No test measures either value.

## Not decided here

- How the collector finds the commit for a HelmRelease event. The research note `agent-ops-trigger-contracts.md` lists this item.
