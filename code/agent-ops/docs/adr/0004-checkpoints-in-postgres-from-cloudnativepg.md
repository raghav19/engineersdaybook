---
status: accepted
---

# The checkpoints stay in Postgres from CloudNativePG

A thread can wait for hours. The wait must survive a restart of the agent.

## Decision

- The graph uses `PostgresSaver` with `durability="sync"`.
- The CloudNativePG operator runs the `Cluster` `agent-ops-db` with 1 instance and a 1Gi volume.
- CloudNativePG writes the Secret `agent-ops-db-app` with the key `uri`. The agent reads only `DATABASE_URI` from a Secret.
- Unit tests use `InMemorySaver`.

## Considered options

- **SQLite on a volume.** The file belongs to one pod. It has no path to a remote or shared database.
- **`InMemorySaver` in the cluster.** A restart loses every wait.

## Consequences

- A move to a remote or HA Postgres changes the Secret and nothing in the code.
- The `Cluster` can grow to more instances.
- The checkpoints of a finished thread stay. Nothing deletes them, and they are the duplicate key of the thread id.
- Renovate bumps cert-manager only. The CloudNativePG chart is out of its scope.
