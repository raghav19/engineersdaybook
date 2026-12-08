---
status: accepted
---

# One commit for each rung

Each ladder result must be reproducible. The cluster must show which rung ran, and Git must show why.

## Decision

- `platform/sync.yaml` names the active vLLM overlay `platform/vllm/overlays/rung-N`.
- To change the rung: edit that path, commit, push. CI publishes the artifact, and Flux applies it.
- The bench Job is in the artifact too. Its name holds the rung and the commit.

## Considered options

- **A `just rung N` recipe that patches the Flux Kustomization path.** Faster, but the change is not in Git.
- **`kubectl apply -k` for vLLM.** Fastest, but vLLM is then not under GitOps.

## Consequences

- Each rung change takes about 2–4 minutes (CI, reconcile, vLLM restart).
- The Git log of `platform/sync.yaml` is the history of all runs.
