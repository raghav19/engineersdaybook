# agent-ops: a GitOps platform on k3s with a fix-PR agent

A Flux change can pass CI and still break the cluster. An agent finds the cause through a read-only view of the cluster and opens a fix PR. A human merges the PR, and the merge is the approval. The agent never writes to the cluster.

## Architecture

![The platform of agent-ops: inside the k3s cluster, Flux applies Git and sends error events to the agent](docs/diagrams/agent-ops.svg)

- Flux applies the folder `platform/` from `main` to a k3s cluster.
- Two triggers start the agent: a Flux error event, and a Prometheus alert through Alertmanager.
- The agent diagnoses with an LLM through a read-only MCP server. It checks its fix and opens a fix PR.
- A human merges the fix PR. Flux applies the merge, and the agent checks the result.
- Checkpoints in Postgres keep each wait across a restart.

## Get started

Run every command on the host. The `just` recipes work only in the folder `code/agent-ops` of the repo. The recipes `up` and `down` refuse to run in the sandbox.

1. Check that no old k3s config exists. A config that turns Traefik off breaks the next PRs:

   ```sh
   test ! -e /etc/rancher/k3s/config.yaml && echo "no old k3s config"
   ```

2. Install k3s. The version is the one that `code/ephemeral-env/README.md` uses:

   ```sh
   curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION=v1.37.1+k3s1 K3S_KUBECONFIG_MODE="644" sh -
   ```

   k3s writes its kubeconfig as root with mode 600 by default, so your user gets `permission denied`. `K3S_KUBECONFIG_MODE` makes `/etc/rancher/k3s/k3s.yaml` readable. Every local user can then read the admin key. If k3s already runs on the host, run `sudo chmod 644 /etc/rancher/k3s/k3s.yaml` once.

   k3s needs a short time to register the node. The recipe `up` waits for it.

3. Copy the kubeconfig to your user. This replaces an existing `~/.kube/config`, so keep a copy first. k3s names the context `default`. Set `KUBE_CONTEXT` if yours has another name:

   ```sh
   mkdir -p ~/.kube
   cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
   chmod 600 ~/.kube/config
   kubectl --context default get nodes
   ```

   The last command must run without `sudo`. If it says `permission denied`, check the mode of `/etc/rancher/k3s/k3s.yaml` (step 2), and run `echo $KUBECONFIG`. `KUBECONFIG` must be empty or name `~/.kube/config`. On a shared host, leave out `K3S_KUBECONFIG_MODE`. Copy with `sudo cp` and `sudo chown "$USER"` in this step.

4. Install these tools: `just`, `kubectl`, `helm` and `yq`. The recipe `check` also needs `kustomize` and `flux-schema`.
5. Go to the project folder. Start from the root of the repo. The next two steps fail in any other folder:

   ```sh
   cd code/agent-ops
   ```

6. Check the manifests. This needs no cluster:

   ```sh
   just check
   ```

7. Hand the cluster to Flux. This is the one manual step:

   ```sh
   just clusters/k3s/up
   ```

   `up` does three things:

   - It waits until the node exists and is Ready.
   - It installs the Flux Operator with Helm.
   - It applies the FluxInstance, and the Operator starts the Flux controllers and the sync from `main`.

   After this step, Flux applies everything else from Git. To test a branch, run `just clusters/k3s/up refs/heads/<branch>`. The branch must be on GitHub.

### Check that it works

```sh
kubectl -n flux-system get fluxinstance flux   # READY True
kubectl -n flux-system get gitrepository       # READY True, with a revision of main
kubectl -n flux-system get kustomization       # READY True
kubectl get namespace agent-ops                # Active
```

### Tear down

```sh
just clusters/k3s/down
```

To delete the cluster too, run `/usr/local/bin/k3s-uninstall.sh`.

## Design

- [The design](docs/design.md): the problem, the approach, the cast, the flows, the lifetimes and the folder tree.
- [The decisions](docs/adr/): one ADR for each main decision.
- [The diagram](docs/diagrams/README.md): the platform picture with its `.drawio` source.
- [The tools for agentic ops on k3s](../../docs/research/agentic-aiops-k3s.md): the research note.
