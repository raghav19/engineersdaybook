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
| Network `default` | The Compose bridge. The proxies and the service `secrets`. Their way to the Internet. |
| Network `k3d-sandbox` | Internal, 172.30.0.0/24. The k3d nodes and the two proxies. |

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

- `docker compose -p sandbox down` removes the networks `sandbox` and `default`. The network `k3d-sandbox` and the cluster stay. `devcontainer up` makes the networks again.
- The addresses on the internal network are fixed. Docker picks the address of the proxy on `default` from its pool.

## The k3d cluster

`devcontainer up` creates a local k3d cluster of 2 nodes and starts it. Your shell and the agents have full admin access with `kubectl`, through the agent proxy. The reasons are in [ADR 0011](adr/0011-k3d-cluster.md).

```text
agent       -> proxy (admin token)  -> API of the cluster
k3d nodes   -> registry-proxy       -> image registries
pods        -> no way out
```

| Part | What it does |
|---|---|
| `initialize.sh` | Creates the network and the cluster if they are absent. Writes a new admin token and the CA of the cluster to `$XDG_RUNTIME_DIR` at each start. |
| `k3d/cluster.yaml` | The nodes, the k3s image and the network. |
| Network `k3d-sandbox` | Internal, 172.30.0.0/24. The nodes and the two proxies. No host address. |
| `policy/agent.yaml` | Allows `k3d-sandbox-serverlb` with each method, and swaps the placeholder for the admin token. |
| Service `registry-proxy` and `policy/registries.yaml` | The registries for image pulls. This proxy has no token. |

Work with it:

- **Turn it off:** `SANDBOX_K3D=0 devcontainer up --workspace-folder .` starts the sandbox with no cluster access. To stop the nodes, run `k3d cluster stop sandbox` on the host.
- **Make a new cluster:** on the host, run `k3d cluster delete sandbox`, then [restart the sandbox](../README.md#restart-the-sandbox). The proxy reads the CA only at its start.
- **Open a web app:** run `kubectl port-forward` in the VS Code terminal. VS Code opens the port on the host.
- **Allow an image registry:** add its host to `policy/registries.yaml`, then run `docker restart sandbox-registry-proxy-1`.

Limits to know:

- The cluster needs rootless Docker. On rootful Docker, `initialize.sh` skips it: a k3d node is privileged, so a cluster admin could become root on the host.
- A pod has no Internet. An app that calls an outside service does not work.
- `kubectl logs -f` shows the lines late and in blocks. The proxy holds a stream until its buffer is full. `kubectl logs` works.
- `kubectl exec`, `cp` and `port-forward` use WebSocket. A client that has only SPDY fails.
- The admin token lives 30 days. Each start of the sandbox makes a new one.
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
- `../k3d/`: the cluster, its admin account and the route of the nodes.
- `../policy/registries.yaml`: the registries for the k3d nodes.
- `../configs/kubeconfig`: the kubeconfig with the placeholder token.
- `../policy/aws-config`: the AWS config of the proxy, with `credential_process`.
- `../../justfile`: the recipe `aws-creds`.

## What comes next

- [Flows](flows.md)
- [Security controls](security-controls.md)
