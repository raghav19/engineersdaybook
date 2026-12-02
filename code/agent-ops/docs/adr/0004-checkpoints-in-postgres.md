---
status: accepted
---

# The checkpoints stay in Postgres, run by the CloudNativePG operator

A thread can wait for hours. The wait must survive a restart of the agent.

## Decision

- The graph uses `PostgresSaver` with `durability="sync"`.
- The CloudNativePG operator runs from a HelmRelease in `platform/addons/cnpg`.
- One `Cluster` named `agent-ops-db` in `platform/addons/postgres` runs Postgres. It has one instance and a 1Gi local-path volume.
- `addons-postgres` waits for `addons-cnpg`, because the operator installs the CRD of the `Cluster`.
- The operator makes the Secret `agent-ops-db-app`. It has the keys `password` and `uri`. `just clusters/k3s/up` makes no database Secret. No file in Git holds the password.
- The agent reads only `DATABASE_URI`, the key `uri` of that Secret.
- Unit tests use `InMemorySaver`.

## Considered options

- **One plain Deployment of `postgres:17-alpine`.** This was the first choice. It needs no operator. But `up` must make a random password, and a rerun of `up` must keep it, because the volume holds the old password.
- **A StatefulSet.** It has the same limits as the Deployment, with more fields.
- **SQLite on a volume.** The file belongs to one pod. It has no path to a remote database.
- **`InMemorySaver` or an `emptyDir` volume.** A recreated pod loses every wait.

## Consequences

- One more HelmRelease and one more namespace (`cnpg-system`) run. A chart bump of the operator is a change that CI does not render.
- A move to a remote Postgres changes the Secret and nothing in the code.
- The `Cluster` can get more instances for a failover. The demo runs one instance and has no backup.
- The checkpoints of a finished thread stay. Nothing deletes them, and they are the duplicate key of the thread id.
- The `Cluster` pins the image `ghcr.io/cloudnative-pg/postgresql:17.11`. A bump of the tag changes the Postgres version of the data on the volume.
- TODO: check the keys of the Secret on the live cluster, with `kubectl -n agent-ops get secret agent-ops-db-app -o jsonpath='{.data}' | jq 'keys'`. The CNPG docs list `password` and `uri`.
