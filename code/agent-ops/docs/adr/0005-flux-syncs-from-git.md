---
status: accepted
---

# Flux syncs from Git

The demo must show that a merge to `main` is a deploy. A merge must reach the cluster without a publish step.

## Decision

- The FluxInstance syncs the folder `code/agent-ops/platform` from a `GitRepository` on `main`. The interval is the default, 1 min.
- `just clusters/k3s/up` takes a Git ref, so a branch can run before it merges.
- The FluxInstance is not in the synced folder. Git cannot delete it, and deleting it uninstalls Flux.
- The Traefik config is in Git too (`platform/addons/traefik`). The host steps are the k3s install and `just clusters/k3s/up`. `up` installs the Flux Operator, applies the FluxInstance and makes the Secret `agent-ops`. Secrets stay out of Git.

## Considered options

- **An OCI artifact that CI publishes.** This is the pattern of `code/ephemeral-env/`. A merge would need a publish step before the cluster sees it.

## Consequences

- A merge reaches the cluster in about one minute.
- `just check` in CI is the only gate before the cluster. It checks schemas and does not render charts. This is the gap that the demo shows.
- The repo must be public, or the sync needs a `pullSecret`.
