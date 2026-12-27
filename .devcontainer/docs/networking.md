# Networking of the agent sandbox

## The idea

- The agent must not reach the Internet or the host directly.
- It gets out only through its proxy.
- A Docker internal network gives this: a container on it has no route out.
- The proxy is on two networks: the internal network and the Compose network `default`.
- nono does not change the network. An agent in nono uses the same proxy as your shell.

## The picture

[![The Docker networks, the proxy on two networks and the blocked routes](diagrams/network.png)](diagrams/network.svg)

## The cast

On the host:

| Part | Job |
|---|---|
| Network `sandbox` | Internal, 10.200.0.0/29. The agent and the proxy. |
| Network `default` | The Compose bridge. The proxy and the service `secrets`. Their way to the Internet. |
| Network `sandbox-k3s-api` | Internal. The agent and the server of the optional [test cluster](#the-test-cluster). |

The containers:

| Container | Job |
|---|---|
| agent, 10.200.0.3 | `runc`. Sends each request to 10.200.0.2:18080. |
| proxy, 10.200.0.2 | `runc`. Ends TLS and swaps the tokens. |

## The flow

- Each request: [Egress request flow](flows.md#egress-request-flow) and [Request decision flow](flows.md#request-decision-flow).

## The addresses

The internal network is a /29, a block of 8 addresses. The gateway takes the first host address, the proxy the next one, and the agent the one after it.

## Why the design looks like this

- `internal: true`: the network has no route to the Internet.
- `inhibit_ipv4`: the bridge has no IPv4 address on the host, so a container cannot reach the host.
- Fixed IPs: `HTTPS_PROXY` and `tunnel_listen` name the proxy by its IP.
- 10.200.0.0/24: this range overlaps no other range on this host.

## Lifetimes

- `docker compose -p sandbox down` removes the networks. `devcontainer up` makes the networks again.
- The addresses on the internal network are fixed. Docker picks the address of the proxy on `default` from its pool.

## The test cluster

The cluster is optional. `k3s/compose.yaml` is a Compose project of its own with two containers: `k3s-server` and `k3s-worker`. The reasons are in [ADR 0011](adr/0011-k3s-test-cluster.md).

The cluster needs two settings on the host:

- **A larger subuid range** than the sandbox: [Check the subuid range](host-setup.md#3-check-the-subuid-range).
- **Port 80 for your user.** Rootless Docker opens ports as your user, and Linux gives a user only the ports from 1024. Check: `sysctl net.ipv4.ip_unprivileged_port_start` prints 80 or less. If not, run:

  ```shell
  echo 'net.ipv4.ip_unprivileged_port_start=80' | sudo tee /etc/sysctl.d/99-rootless-port80.conf
  sudo sysctl --system
  ```

**On the host:** the commands are in [Use the test cluster](../README.md#use-the-test-cluster). `just cluster-up` also adds the context `sandbox-k3s` to your kubeconfig. Your current context stays.

**In the sandbox:** run `kubectl get nodes`. If it lists 2 nodes with `Ready`, use `kubectl` and `helm`. If it fails, the cluster is off. Ask the user to run `just cluster-up` on the host, then stop.

After a reboot of the host, the cluster is off. Run `just cluster-up` to use it again.

### Open a web UI

All web UIs share one port on your machine, `127.0.0.1:80`. Traefik of k3s selects the UI by its host name. A browser sends each name that ends with `.localhost` to your machine, so you do not edit `/etc/hosts`. In the sandbox, use `curl -H 'Host: grafana.localhost' http://k3s-server`.

Give the `HTTPRoute` or the `Ingress` such a host name. For example, `grafana.localhost` opens at `http://grafana.localhost`. The Gateway API needs `code/agent-ops/platform/addons/traefik`, which turns it on in Traefik.

To install the platform of `code/agent-ops`, run this on the host in that folder: `KUBE_CONTEXT=sandbox-k3s just clusters/k3s/up`. Then open:

- **Grafana:** `http://grafana.localhost`, with the user `admin`. Get the password with `kubectl --context sandbox-k3s -n monitoring get secret kube-prometheus-stack-grafana -o jsonpath='{.data.admin-password}' | base64 -d`.
- **Prometheus:** `http://prometheus.localhost`.
- **Bookinfo:** `http://bookinfo.localhost/productpage`.

### The ways in and out

| Way | Result |
|---|---|
| The agent to the API and the web ports of `k3s-server` | Open, on the network `sandbox-k3s-api` |
| Your machine to the API at `127.0.0.1:16443` and to the web UIs at `127.0.0.1:80` | Open |
| A pod or a node to the Internet | Open. The proxy does not see it, so do not put a real secret in the cluster |
| A pod or a node to your machine, the local network, the agent, the proxy | Blocked by the firewall rules in `k3s/node.sh` |

`127.0.0.1:80` and `127.0.0.1:16443` are the only ports on your machine. The other ports in `k3s/compose.yaml` are open only between the containers. Trap: `ss -ltn` shows `0.0.0.0` for the two ports, because rootless Docker opens them that way. A connection to the network address of your machine still gets a reset and no data.

A privileged pod is root in its node, but not on your machine. It cannot change the firewall rules, because they are outside the network namespace of the cluster. It sees no device and no file of your machine.

The agent gets the certificates from the volume `sandbox-k3s-tls`, read-only. `configs/kubeconfig` is a fixed file of this repo. A kubeconfig from the cluster could hold an `exec` command, which would run in the sandbox.

### The image cache

Each node keeps its images in a Docker volume on your disk: `sandbox-k3s_server-images` and `sandbox-k3s_worker-images`. A new cluster uses them, so an addon that you installed before does not download again.

- **One version of each image.** When a container uses a version, the node removes the other versions of that image within some minutes. Two versions stay only while containers use both.
- **An image that no container uses** stays, in one version. The next project that needs it starts fast.
- Kubernetes has no such rule. It removes images only by disk space or by [age](https://kubernetes.io/docs/concepts/architecture/garbage-collection/#container-image-lifecycle), and a restart resets the age. So `k3s/node.sh` has a small loop for it.

An agent is root in the nodes, so it can change a cached image, and a wipe keeps that image. To empty the cache, stop the cluster, then remove the two volumes:

```shell
just cluster-down
docker volume rm sandbox-k3s_server-images sandbox-k3s_worker-images
```

### Reset the cluster

`just cluster-wipe` and `just cluster-up` give a new cluster. An agent can do the same with only `kubectl`. Each node starts empty when the file `keep` is missing:

```shell
reset() { kubectl debug node/$1 --profile=sysadmin --image=busybox:1.37 -- sh -c "rm /host/var/lib/rancher/keep; sleep $2; pkill -9 -f '^k3s (server|agent)'"; }
reset k3s-worker 20  # The worker must start after the server has its new token.
sleep 3
reset k3s-server 0
```

Done when `kubectl get nodes` lists 2 nodes with `Ready` and an `AGE` below 2 minutes. It takes about 1 minute. The new cluster has new certificates. The sandbox gets them at once. On the host, run `just cluster-up` to renew the context `sandbox-k3s`. It also starts a worker that stays out.

### Limits

- **The kernel is shared.** An addon that changes the kernel, such as Cilium, does not work. A kernel bug can open a way out of the container.
- **Memory.** The limits are in `k3s/compose.yaml`. Addons go to the worker first.
- **Between the nodes,** a pod with `hostNetwork` is open only on the ports 9100 and 10250, and on 80, 443 and 6443 of the server.
- **A new Wi-Fi network** can stop an image download that runs. Restart the pod.
- `docker compose -p sandbox down` prints `Resource is still in use` for `sandbox-k3s-api` while the cluster runs. This is not an error.
- The hook `deny-delete.sh` stops `kubectl delete` of an agent on this cluster too. `helm uninstall` and a [reset](#reset-the-cluster) work.

## The AWS API

The agent runs the AWS CLI, Terraform and the AWS MCP server through the agent proxy. The sandbox holds placeholder keys. The client signs each AWS request with the key (SigV4), so the proxy cannot swap a placeholder as it does for a token. The transform `aws_auth` of iron-proxy removes the placeholder signature and signs the request again with real role credentials. The role credentials come from an AWS profile on the host, and expire with the role session.

| Part | What it does |
|---|---|
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` in `compose.yaml` | The placeholder keys of the agent. The AWS CLI and the AWS SDKs sign with them. |
| `AWS_CA_BUNDLE` in `compose.yaml` | Makes the AWS CLI trust the proxy CA. The CLI has its own CA bundle. |
| Rule `*.amazonaws.com` in `policy/agent.yaml` | Allows all methods to the AWS APIs. |
| `aws-mcp` in `configs/managed-mcp.json` | Starts `mcp-proxy-for-aws-cli` (image tool, `agent/tools/runtimes.toml`). It signs each MCP call with the placeholder keys and sends it to `aws-mcp.us-east-1.api.aws`. |
| Rule `aws-mcp.us-east-1.api.aws` in `policy/agent.yaml` | Allows all methods to the AWS MCP server. |
| Transform `aws_auth` in `policy/agent.yaml` | Reads the region and the service from the placeholder signature, and signs again. It signs the AWS APIs and the AWS MCP server. |
| `policy/aws-config` and `AWS_CONFIG_FILE` | Give the transform the credentials: `credential_process` reads `/run/secrets/AWS_CREDENTIALS`. |
| Recipe `aws-creds` in the `justfile` | On the host, gets the role credentials of an AWS profile. The service `secrets` writes them to `AWS_CREDENTIALS` in the volume `tokens`. |

Limits to know:

- The permission set of the role is the only limit on what the agent can do. The proxy does not limit the actions. With `AdministratorAccess`, an injected agent can do all that you can do, also make an access key that does not use the proxy.
- An injected agent can write data to a bucket or a queue in another account, if the role can write to it. A policy with the condition `aws:ResourceAccount` can stop this. TODO: test a deny on `aws:ResourceAccount` in the permission set. Check: `aws s3 cp` to a bucket of another account gets `AccessDenied`, and the EKS AMI lookup (`ssm get-parameter` on `/aws/service/...`) still works.
- A request to `*.amazonaws.com` with no SigV4 signature gets `400` with `missing_sigv4`. Examples: a plain `curl` or WebFetch of a public object, and a pre-signed URL. Use the AWS CLI, or `curl --aws-sigv4 "aws:amz:<region>:<service>" --user "$AWS_ACCESS_KEY_ID:$AWS_SECRET_ACCESS_KEY"`.
- `aws ecr get-login-password` gives the agent a real registry token for 12 hours.
- The AWS MCP server sends the API calls of its tools, for example `aws___run_script`, to the AWS services with the role. The proxy sees only the MCP calls. The role is also the limit here. The condition key `aws:ViaAWSMCPService` can deny actions through the MCP server only.
- The proxy keeps the credentials in memory until they expire. A new `just aws-creds` takes effect after that. TODO: check if `just proxy-reload` applies a new profile at once. Check: after `just aws-creds sandbox` and a reload, `aws sts get-caller-identity` shows the new role.

Do these steps once:

1. Make a profile on the host that gives role credentials. Examples: an IAM user that assumes a role with MFA (`role_arn`, `source_profile`, `mfa_serial`), or an IAM Identity Center profile (`aws configure sso`). For a smaller role, make a second role and a second profile, for example `sandbox`.
2. Merge the image update ([Update the agent image](../README.md#update-the-agent-image)). [Restart the sandbox](../README.md#restart-the-sandbox).

Do these steps after each sandbox start, and when the role session expires:

1. On the host, in your main checkout, run `just aws-creds` (profile `admin`) or `just aws-creds sandbox`. The AWS CLI asks for the MFA code if the profile needs it. For an SSO profile, run `aws sso login` first. The recipe prints the expiry time.
2. Check it, in the sandbox:
   - `aws sts get-caller-identity` shows `assumed-role/<role>/...`.
   - Without the file, the same command gets `502` with `credential_unavailable`.
   - `curl -sS -o /dev/null -w '%{http_code}\n' https://sts.amazonaws.com/` prints `400`. The proxy rejects a request with no signature.
   - In Claude Code, `/mcp` shows `aws-mcp` as connected. Ask the agent to run `sts get_caller_identity` with `aws___run_script`. It shows the same role.

`docker compose -p sandbox stop` deletes the file with the other secrets. To see a rejected AWS call, run `docker logs sandbox-proxy-1 2>&1 | grep aws_auth`.

## Where each part is in the repo

- `../compose.yaml`: the networks, the fixed IPs and `HTTPS_PROXY`.
- `../policy/agent.yaml`: `tunnel_listen`, the address of the tunnel and the transform `aws_auth`.
- `../k3s/compose.yaml`: the optional test cluster.
- `../k3s/Dockerfile`: the node image and the k3s version.
- `../k3s/node.sh`: the start of a node, with its firewall rules and the image loop.
- `../k3s/server.yaml` and `../k3s/worker.yaml`: the k3s config of each node.
- `../configs/kubeconfig`: the kubeconfig of the agent. The certificates come from the cluster.
- `../policy/aws-config`: the AWS config of the proxy, with `credential_process`.
- `../../justfile`: the recipes `aws-creds`, `cluster-up`, `cluster-down` and `cluster-wipe`.

## What comes next

- [Flows](flows.md)
- [Security controls](security-controls.md)
