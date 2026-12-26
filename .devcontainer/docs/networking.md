# Networking of the agent sandbox

## The idea

- The agent must not reach the Internet or the host directly.
- It gets out only through its proxy.
- A Docker internal network gives this: a container on it has no route out.
- The proxy is on three networks: the internal network, the network of the k3d cluster and the Compose network `default`.
- nono does not change the network. An agent in nono uses the same proxy as your shell.

## The picture

[![The Docker networks, the proxy on two networks and the blocked routes](diagrams/network.png)](diagrams/network.svg)

## The cast

On the host:

| Part | Job |
|---|---|
| Network `sandbox` | Internal, 10.200.0.0/29. The agent and the proxy. |
| Network `default` | The Compose bridge. The proxy and the service `secrets`. Their way to the Internet. |
| Network `sandbox-k3d-api` | Internal, 172.30.0.0/24. The proxy and the API load balancer of the optional k3d cluster. |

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

- `docker compose -p sandbox down` removes the networks. With a k3d cluster that runs, `sandbox-k3d-api` stays and Compose prints `Resource is still in use`. `devcontainer up` makes the networks again.
- The addresses on the internal network are fixed. Docker picks the address of the proxy on `default` from its pool.

## The k3d cluster

The cluster is optional. It is a normal k3d cluster on the host: 1 control plane and 2 workers. In the sandbox, your shell and the agents are admin. `kubectl` goes through the agent proxy, which holds the admin token. The reasons are in [ADR 0011](adr/0011-k3d-cluster.md).

On the host, in your main checkout, with the sandbox started:

- `just cluster-up` creates the cluster, or starts it if it exists. It connects the API load balancer to `sandbox-k3d-api` and gives the proxy a new admin token and the CA. Then it restarts only the proxy, because the proxy reads the CA only at its start. The network of the sandbox stops for some seconds.
- `just cluster-down` deletes the cluster and all that is in it.

`k3d.yaml` declares the cluster. After you change that file, run `just cluster-down` and `just cluster-up`.

Check: `kubectl get nodes` in the sandbox lists 3 nodes. On the host, use `kubectl --context k3d-sandbox`.

Run `just cluster-up` again after a reboot of the host, because the token is in RAM. Run it also after 30 days, when the token expires, and if you removed the sandbox while the cluster was stopped. A restart of the sandbox keeps the access.

| Part | What it does |
|---|---|
| `k3d.yaml` | The nodes, the k3s image, the API port and the admin account. |
| `just cluster-up` | Writes the admin token and the CA to `$XDG_RUNTIME_DIR`. `initialize.sh` makes both files empty if they are missing. It stops if Docker is not rootless. |
| Network `sandbox-k3d-api` | The proxy and the API load balancer. No node is on it: a privileged pod could then use the agent proxy and its tokens. |
| `policy/agent.yaml` | Allows `k3d-sandbox-serverlb` with each method, and swaps the placeholder for the admin token. |

### The guardrails

A k3d node is privileged, and root in it is your user on the host. In a test with no guardrails, a node opened `/dev/uinput`, the virtual keyboard. So `k3d.yaml` has two guardrails that a cluster admin cannot change:

1. **No pod gets access to its node.** Each namespace has the Pod Security level [`baseline`](https://kubernetes.io/docs/concepts/security/pod-security-standards/#baseline) of Kubernetes. It refuses a pod that is privileged or uses the network, the processes or the disk of its node. One small policy locks it: no label can change the level, and no volume can use the disk of the node. The API server reads both [from disk](https://kubernetes.io/docs/reference/access-authn-authz/manifest-admission-control/), so an admin cannot change them.
2. **No pod reaches your machine or the local network.** `k3d-lan.sh` closes the routes of each node to private addresses. The port rules of nono cannot do this: they limit only the agent in the sandbox, not a pod.

What a pod can still do: run as root in its own container, and use the Internet.

What does not work because of guardrail 1:

- **Storage on the disk of the node.** The cluster has no storage class, so a `PersistentVolumeClaim` stays `Pending`. Use `emptyDir`: the data goes away with the pod.
- **Services of type `LoadBalancer`.** Use `kubectl port-forward`.
- Tools that need the node, for example a CNI, a CSI driver, a node exporter or Falco.

Limits to know:

- **A pod has open Internet.** An agent that is admin can start a pod that sends data out, and the proxy does not see it.
- **Only on rootless Docker.** On rootful Docker, root in a k3d node is root on the host.
- A pod cannot reach the agent, or the agent proxy with its tokens.
- **The sandbox cannot delete the cluster.** It has no Docker socket, and only Docker on the host can remove the nodes. An admin can still delete or break all that is in the cluster. Then create it again.
- `kubectl logs -f`, `kubectl get -w`, `kubectl rollout status` and `kubectl wait` can hang, because the proxy holds a stream until its buffer is full. Use `kubectl get` and `kubectl logs`. The fix is in the iron-proxy source, after 0.65.0 ([#234](https://github.com/ironsh/iron-proxy/pull/234)).
- `kubectl exec`, `cp` and `port-forward` use WebSocket. A client that has only SPDY fails.
- The hook `deny-delete.sh` still stops `kubectl delete` of an agent.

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
- `../policy/agent.yaml`: `tunnel_listen`, the address of the tunnel, the rule for the cluster and the transform `aws_auth`.
- `../k3d.yaml` and `../k3d-lan.sh`: the optional cluster, its admin account and its guardrails.
- `../configs/kubeconfig`: the kubeconfig with the placeholder token.
- `../policy/aws-config`: the AWS config of the proxy, with `credential_process`.
- `../../justfile`: the recipes `aws-creds`, `cluster-up` and `cluster-down`.

## What comes next

- [Flows](flows.md)
- [Security controls](security-controls.md)
