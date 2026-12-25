# Networking of the agent sandbox

## The idea

- The agent must not reach the Internet or the host directly.
- It gets out only through its proxy.
- A Docker internal network gives this: a container on it has no route out.
- The proxy runs on the host. It listens on the host address of the internal network.
- nono does not change the network. An agent in nono uses the same proxy as your shell.
- The BuildKit socket of the host is not a network. A build and its base-image pull go from the host `buildkitd`, not through the proxy: [ADR 0005](adr/0005-host-buildkit-for-your-shell.md).

## The picture

The diagram still shows the proxy in its own container (TODO: #802).

[![The Docker networks, the proxy on two networks and the blocked routes](diagrams/network.png)](diagrams/network.svg)

## The cast

On the host:

| Part | Job |
|---|---|
| Network `sandbox0` | Internal, 10.200.1.0/29. The bridge has the same name. |
| Service `sandbox-proxy`, 10.200.1.1:18080 | Ends TLS, swaps the tokens and sends the request out from the host. |
| `ufw` | Lets the agent reach port 18080 only. |
| Container `agent`, 10.200.1.2 | `runc`. Sends each request to 10.200.1.1:18080. |

## The flow

- Each request: [Egress request flow](flows.md#egress-request-flow) and [Request decision flow](flows.md#request-decision-flow).

## The addresses

The internal network is a /29, a block of 8 addresses. The host takes the first address, and the agent the next one.

## Why the design looks like this

- `--internal`: the network has no route to the Internet.
- `init.sh` makes the network, not Compose: the proxy listens on its address, so it must exist before the proxy starts.
- The bridge has an address on the host. Only the `ufw` default `deny (incoming)` stops the agent at the other ports of the host. Check it in the sandbox: `curl -m 3 --noproxy '*' http://10.200.1.1:22` times out.
- Fixed IPs: `HTTPS_PROXY` and `tunnel_listen` name the proxy by its IP.
- 10.200.1.0/29: this range overlaps no other range on this host.

## Lifetimes

- The network stays after `docker compose -p sandbox down` and after a reboot. To remove it, stop the sandbox and the proxy, then run `docker network rm sandbox0`.
- The addresses are fixed.

## The k3s API

The agent reads the k3s cluster through the agent proxy. The sandbox holds a placeholder token. The proxy replaces it with the real token (`KUBE_TOKEN`, from Bitwarden) for the name `kubernetes` only.

| Part | What it does |
|---|---|
| `policy/hosts` | The `/etc/hosts` of the proxy. It points the name `kubernetes` to the host gateway of Docker, `172.17.0.1`. k3s listens there on port 6443. |
| `proxy.sh`, and `SSL_CERT_DIR` in `sandbox-proxy.service` | `proxy.sh` copies the CA of k3s from `/etc/rancher/k3s/k3s.yaml`. The proxy then trusts the CA of k3s, and the system CAs. Without k3s, the proxy starts with no k3s CA. |
| Deny list in `policy/agent.yaml` | Has no entry for `172.16.0.0/12` (the Docker networks). The host gateway `172.17.0.1` is in this range. |
| Rules in `policy/agent.yaml` | Allow `CONNECT`, and `GET` and `HEAD` for the Kubernetes API paths, on port 6443 only. A write or another port gets `403`. |
| ClusterRole `sandbox-reader` | Limits what the token can read. It has no Secrets and no write verbs. |

Limits to know:

- The agent has no direct route to the host. The proxy connects for the agent after the allowlist accepts the request.
- The allowlist is default deny. A request to an IP address gets `403`.
- The deny list no longer covers the Docker networks. Only a name that resolves into them can use this. Today that is `kubernetes`.
- The proxy runs on the host, so `ufw` does not filter its calls to the host. The key `ports` in the rules is the limit.

The kubeconfig is `configs/kubeconfig`, a read-only mount. `KUBECONFIG` in `compose.yaml` points to it, for `kubectl` and for the MCP server. It holds the placeholder, so the agent cannot change the server or the user.

Do these steps once:

1. Flux applies `code/agent-ops/platform/addons/sandbox-access`. On the host, make the token and store it in Bitwarden as `KUBE_TOKEN`: `kubectl -n sandbox-access create token sandbox-reader --duration=2160h`.
2. On the host, run `ip -br addr show docker0`. The address must equal the address in `policy/hosts`.
3. Merge the image update ([Update the agent image](../README.md#update-the-agent-image)). [Restart the sandbox](../README.md#restart-the-sandbox).
4. Check it:
   - `kubectl get namespaces` lists the namespaces. The placeholder alone gets `401`.
   - `kubectl delete pod -n <ns> <pod>` gets `403` from the proxy.
   - `kubectl get secrets -A` gets `403` from the cluster.
   - `curl -sS -m 5 -o /dev/null -w '%{http_code}\n' https://172.17.0.2:6443/api` prints `403`. The allowlist rejects an unlisted host.
   - `curl -sS -m 5 https://kubernetes:9100/metrics` shows the port limit: `403`.

   Do not use `kubectl auth whoami` or `kubectl auth can-i`. They send a `POST`, and the proxy refuses it.

The token expires after 90 days, and the API then returns `401`. To rotate it, make a new token, update `KUBE_TOKEN` in Bitwarden, and [restart the sandbox](../README.md#restart-the-sandbox). To see a refused call, run `journalctl --user -u sandbox-proxy -o cat | grep rejected_by`.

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
| `policy/aws-config` and `AWS_CONFIG_FILE` | Give the transform the credentials: `credential_process` reads the file `AWS_CREDENTIALS`. |
| Recipe `aws-creds` in the `justfile` | On the host, writes the role credentials of an AWS profile to `$XDG_RUNTIME_DIR/sandbox-proxy/AWS_CREDENTIALS`. |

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

systemd deletes the file with the other tokens when the proxy stops. To see a rejected AWS call, run `journalctl --user -u sandbox-proxy -o cat | grep aws_auth`.

## Where each part is in the repo

- `../init.sh`: the network.
- `../compose.yaml`: the fixed IP of the agent and `HTTPS_PROXY`.
- `../policy/agent.yaml`: `tunnel_listen`, the address of the tunnel, the k3s rules and the transform `aws_auth`.
- `../configs/kubeconfig`: the kubeconfig with the placeholder token.
- `../policy/aws-config`: the AWS config of the proxy, with `credential_process`.
- `../../justfile`: the recipe `aws-creds`.

## What comes next

- [Flows](flows.md)
- [Security controls](security-controls.md)
