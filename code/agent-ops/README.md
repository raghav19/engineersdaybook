# agent-ops: a GitOps platform on k3s with a fix-PR agent

A Flux change can pass CI and still break the cluster. An agent finds the cause through a read-only view of the cluster. Then it opens a fix PR. A human merges the PR, and the merge is the approval. The agent never writes to the cluster.

## Architecture

![The platform of agent-ops: inside the k3s cluster, Flux applies Git and sends error events to the agent](docs/diagrams/agent-ops.svg)

- Flux applies the folder `platform/` from `main` to a k3s cluster.
- Two triggers start the agent: a Flux error event and a Prometheus alert.
- The agent diagnoses with an LLM through a read-only MCP server. It checks its fix and opens a fix PR.
- A human merges the fix PR. Flux applies the merge, and the agent checks the result.
- Postgres, run by the CloudNativePG operator, keeps each wait across a restart of the agent.

## Get started

Run every command on the host. The `just` recipes work only in the folder `code/agent-ops`. The sandbox refuses the recipes `up` and `down`.

Each step ends with a check. Start the next step only when the check passes.

1. Check for an old k3s config:

   ```sh
   test ! -e /etc/rancher/k3s/config.yaml && echo "no old k3s config"
   ```

   Check: the command prints `no old k3s config`. The next PRs need the default k3s packages, and an old config can disable Traefik.

2. Prepare the host for k3s. Install `crun`, add your user to the group `k3s-admin`, and install the k3s config drop-in. Start from the root of the repo:

   ```sh
   sudo pacman -S crun
   sudo groupadd k3s-admin
   sudo usermod -aG k3s-admin "$USER"
   sudo install -D -m 0644 code/agent-ops/clusters/k3s/config.yaml.d/agent-ops.yaml /etc/rancher/k3s/config.yaml.d/agent-ops.yaml
   ```

   Then log out and log in again. The new group applies only after a new login.

   The drop-in makes `crun` the default runtime of k3s. It also makes k3s write its kubeconfig with mode 640 and the group `k3s-admin`. Only members of `k3s-admin` can read the admin key. The drop-in gives the reasons.

   Check: `id -nG` lists `k3s-admin`, and `command -v crun` prints a path.

3. Install k3s and wait for the node. The version is the one in `code/ephemeral-env/README.md`:

   ```sh
   curl -sfL https://get.k3s.io | sudo INSTALL_K3S_VERSION=v1.37.1+k3s1 sh -
   sleep 30
   sudo k3s kubectl wait --for=condition=Ready node --all --timeout=5m
   ```

   The `sleep` gives k3s time to register the node. Without it, the wait fails with `no matching resources found`.

   If k3s already runs on the host, do step 2. Then restart k3s once. k3s reads the drop-in and finds `crun` only when it starts:

   ```sh
   sudo systemctl restart k3s
   ```

   Pods that run before the restart keep `runc` until they restart.

   Check: the wait prints `condition met` for the node. Then run these commands:

   ```sh
   stat -c '%a %G' /etc/rancher/k3s/k3s.yaml                              # 640 k3s-admin
   sudo k3s kubectl get runtimeclass crun                                 # lists crun
   sudo grep crun /var/lib/rancher/k3s/agent/etc/containerd/config.toml   # default_runtime_name = "crun"
   ```

   Make sure that a new pod runs with `crun`:

   ```sh
   sudo k3s kubectl run crun-check --image=busybox:1.37 --restart=Never -- sleep 300
   sudo k3s kubectl wait --for=condition=Ready pod/crun-check --timeout=2m
   sudo k3s crictl inspect $(sudo k3s crictl ps -q --name crun-check) | grep binary_name
   sudo k3s kubectl delete pod crun-check
   ```

   Check: `grep` prints `"binary_name": "/usr/bin/crun"`.

4. Copy the kubeconfig to your user. This step replaces `~/.kube/config`, so keep a copy of the old file. k3s names the context `default`. Set `KUBE_CONTEXT` for another name:

   ```sh
   mkdir -p ~/.kube
   cp /etc/rancher/k3s/k3s.yaml ~/.kube/config
   chmod 600 ~/.kube/config
   kubectl --context default get nodes
   ```

   Check: the last command lists the node without `sudo`.

   If it prints `permission denied`, check two things. First, `stat -c '%a %G' /etc/rancher/k3s/k3s.yaml` prints `640 k3s-admin`, and `id -nG` lists `k3s-admin` (steps 2 and 3). Second, `echo $KUBECONFIG` prints nothing or `~/.kube/config`.

5. Install these tools: `just`, `kubectl`, `helm` and `yq`. The recipe `check` also needs `kustomize` and `flux-schema`:

   ```sh
   for t in just kubectl helm yq kustomize flux-schema; do command -v $t > /dev/null || echo "missing: $t"; done
   ```

   Check: the command prints nothing.

6. Change to the project folder. Start from the root of the repo:

   ```sh
   cd code/agent-ops
   ```

   Check: `ls justfile` prints `justfile`.

7. Check the manifests. This step needs no cluster:

   ```sh
   just check
   ```

   Check: the command exits with 0, and each summary line says `Invalid: 0`.

8. Start Flux on the cluster. This is the one manual step. After it, Flux applies everything else from Git:

   ```sh
   just clusters/k3s/up
   ```

   Check: run the commands in the next section. To test a branch, run `just clusters/k3s/up refs/heads/<branch>`. The branch must be on GitHub.

### Check that it works

```sh
kubectl -n flux-system get fluxinstance flux   # READY True
kubectl -n flux-system get gitrepository       # READY True, with a revision of main
kubectl -n flux-system get kustomization       # READY True
kubectl get namespace agent-ops                # Active
kubectl -n kube-system get svc traefik         # EXTERNAL-IP lists an address of the node
curl -ik https://<EXTERNAL-IP>                 # 404, with the certificate CN=TRAEFIK DEFAULT CERT
```

The `curl` request goes through ServiceLB to Traefik. Traefik has no route for this request, so `404` is the correct answer. Use `-k` because the default certificate is self-signed.

### Firewall (optional)

Skip this section if the host has no host firewall, or if the firewall of the provider already blocks the public ports.

The k3s docs recommend `ufw disable`. To keep `ufw`, k3s needs these rules (source: `docs.k3s.io/installation/requirements`):

```sh
sudo ufw allow 6443/tcp                   # the API server
sudo ufw allow from 10.42.0.0/16 to any   # the pods
sudo ufw allow from 10.43.0.0/16 to any   # the services
```

The two ranges are the k3s defaults. `firewalld` needs the same port and ranges. The page above has its commands.

On a host with a public IP, replace the first rule. Allow `6443` only from the machine that runs `kubectl`:

```sh
sudo ufw allow from <your-ip> to any port 6443 proto tcp
```

ServiceLB publishes the ports 80 and 443 and the NodePorts of Traefik with iptables rules, not with a listening socket. So `ss` does not show them. These rules run before the input rules of a host firewall such as `ufw`. Because of this, `ufw` may not close these ports to the public.

If the host has a public IP, test from the public internet, for example from a mobile hotspot:

```sh
curl -m 5 -sk -o /dev/null -w "%{http_code}\n" https://<public-ip>
```

Check: the command prints `000`. If it prints `404`, close the ports in the firewall of the provider. Test each NodePort of `kubectl -n kube-system get svc traefik` the same way.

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
