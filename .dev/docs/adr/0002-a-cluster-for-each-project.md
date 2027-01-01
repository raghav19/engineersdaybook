---
status: accepted
---

# Each project has its own k3d cluster, and Flux deploys to it

A project that needs a cluster has its own `k3d.yaml` in `code/<project>/`. You create the cluster, Flux deploys everything from Git, and the agent only reads. `.dev/` has Podman, and no cluster. The plan is in [#873](https://github.com/raghav19/engineersdaybook/issues/873).

## Decision

- **You create and delete each cluster**, with `just cluster-up` and `just cluster-down` of the project. k3d runs on rootless Podman.
- **Flux deploys everything**, also operators and CRDs, from the Kustomize and Flux manifests of the project.
- **Flux follows `main`.** To test a branch before the merge, read its diff, then point Flux at the branch. Go back to `main` after the test.
- **The agent writes Git and reads the cluster.** It gets no Podman socket and no right to change the cluster.
- **Checks run before the cluster.** The commit hooks check the YAML, and check the manifests against their schemas with `flux-schema`.

## Why

- The projects need different clusters, for example more memory or other ports.
- The Podman socket can mount your home folder in a container. Then nono protects nothing.
- A k3d node is a privileged container. Root in it is your user, also with rootless Podman. So an admin of the cluster can pass nono.

## Consequences

- Flux is an admin of the cluster. While Flux follows a branch of the agent, each push of the agent has that power.
- Two clusters can run at the same time only with different names, ports, subnets and image volumes.
- This changes ADR 0001: the agent can get read access to a cluster. Until #873 adds that access, the agent has none.
