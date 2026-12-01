# agent-ops: a GitOps platform on k3s with a fix-PR agent

A Flux change can pass CI and still break the cluster. In this project, an agent finds the cause through a read-only view of the cluster. Then it opens a fix PR. A human merges the PR, and the merge is the approval.

The agent never writes to the cluster. Git is the only path for a change. [The design](docs/design.md) has the problem, the approach, the flows and the reasons.

## Status

**In progress.** Only the Flux bootstrap is on `main`. The steps below build it on a fresh k3s. Nothing ran on a cluster yet.

Not done:

- The addons: Traefik, cert-manager, Postgres, Prometheus with Alertmanager and the MCP server.
- The demo app, Bookinfo.
- The agent.

## What the cluster looks like

The cluster is a fresh k3s with its default packages. Do not start it with `--disable traefik`, because the next PRs need Traefik. After `up`, it has these namespaces:

- `flux-system`: the Flux Operator and the four Flux controllers.
- `agent-ops`: an empty namespace for the agent, its database and the MCP server.

Flux syncs the folder `platform/` from `main` every minute.

## Set up from scratch

Run every command on the host, in the folder `code/agent-ops`. The recipes `up` and `down` refuse to run in the sandbox.

1. Check that no old k3s config exists. A config that turns Traefik off breaks the next PRs:

   ```sh
   test ! -e /etc/rancher/k3s/config.yaml && echo "no old k3s config"
   ```

2. Install k3s. The version is the one that `code/ephemeral-env/README.md` uses:

   ```sh
   curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION=v1.37.1+k3s1 sh -
   sudo k3s kubectl wait --for=condition=Ready node --all --timeout=5m
   ```

3. Copy the kubeconfig to your user. k3s names the context `default`. Set `KUBE_CONTEXT` if yours has another name:

   ```sh
   mkdir -p ~/.kube && sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config && sudo chown "$USER" ~/.kube/config
   ```

4. Install these tools: `just`, `kubectl`, `helm` and `yq`. The recipe `check` also needs `kustomize` and `flux-schema`.
5. Check the manifests. This needs no cluster:

   ```sh
   just check
   ```

6. Hand the cluster to Flux. This is the one manual step:

   ```sh
   just clusters/k3s/up
   ```

   `up` does three things:

   - It waits until the node is Ready.
   - It installs the Flux Operator with Helm.
   - It applies the FluxInstance, and the Operator starts the Flux controllers and the sync from `main`.

   After this step, Flux applies everything else from Git. To test a branch, run `just clusters/k3s/up refs/heads/<branch>`. The branch must be on GitHub.

## Check that it works

```sh
kubectl -n flux-system get fluxinstance flux   # READY True
kubectl -n flux-system get gitrepository       # READY True, with a revision of main
kubectl -n flux-system get kustomization       # READY True
kubectl get namespace agent-ops                # Active
```

## Versions of the bootstrap

The file `clusters/k3s/justfile` tracks the version of the Flux Operator and the version of Flux. The Operator installs only the Flux versions that its image embeds. The comment in the justfile links to that list. To change a version, edit the justfile and run `up` again.

## Change the platform

Edit a file in `platform/`, run `just check`, and merge to `main`. Flux applies the change within about a minute.

## Tear down

```sh
just clusters/k3s/down
```

To delete the cluster too, run `/usr/local/bin/k3s-uninstall.sh`.

## Docs

- [The design](docs/design.md): the problem, the approach, the cast, the flows, the lifetimes and the folder tree.
- [The decisions](docs/adr/): one ADR for each main decision.
- [The diagram](docs/diagrams/README.md): the platform picture with its `.drawio` source.
- [The tools for agentic ops on k3s](../../docs/research/agentic-aiops-k3s.md): the research note.

## Folders

| Folder | Content |
|---|---|
| `clusters/k3s/` | The files that you apply from the host: the FluxInstance and the recipes `up` and `down`. |
| `platform/` | The folder that Flux syncs from Git. |
| `docs/` | The design, the ADRs and the diagram. |
