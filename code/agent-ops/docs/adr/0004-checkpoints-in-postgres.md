---
status: accepted
---

# The checkpoints stay in Postgres, run as one plain Deployment

A thread can wait for hours. The wait must survive a restart of the agent.

## Decision

- The graph uses `PostgresSaver` with `durability="sync"`.
- One Deployment runs `postgres:17-alpine`. It has a 1Gi local-path volume and a Service. All three objects are in one file.
- The Secret `agent-ops-db` has the keys `password` and `uri`. `just clusters/k3s/up` makes it once, with a random password. It is not in Git.
- The agent reads only `DATABASE_URI`, the key `uri`.
- Unit tests use `InMemorySaver`.

## Considered options

- **The CloudNativePG operator.** It adds an operator, CRDs and a HelmRelease for one demo database. The demo does not need its failover and backup.
- **A StatefulSet.** It gives the same result with more fields. The demo has one replica.
- **SQLite on a volume.** The file belongs to one pod. It has no path to a remote database.
- **`InMemorySaver` or an `emptyDir` volume.** A recreated pod loses every wait.

## Consequences

- A move to a remote or HA Postgres changes the Secret and nothing in the code.
- The database has no failover and no backup.
- A rerun of `up` keeps the Secret, because the volume holds the old password.
- The checkpoints of a finished thread stay. Nothing deletes them, and they are the duplicate key of the thread id.
- The image tag `17-alpine` moves to new minor versions.
