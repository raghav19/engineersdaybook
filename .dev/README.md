# The agent on the host

Claude runs on your machine, in nono, in its own clone. iron-proxy is its only way out. This folder is the whole setup. You edit it here, and one command applies it. Only root can change the copy that runs.

```text
.dev/
├── mise.toml       # the overview: it includes the setup.toml of each folder, and has the order of the steps
├── agent/          # the sandbox: what the agent can open
├── claude/         # how Claude starts, its rules and its MCP servers
├── claude-hooks/   # commit-on-stop: commits the work at the end of each turn
├── git/config      # the bot name of the agent, and prek at each commit
├── proxy/          # the allowed hosts and the tokens
└── podman/         # rootless Podman, for the containers and clusters of the projects
```

## Install

```bash
mise trust .dev && mise -C .dev bootstrap
```

`mise.toml` declares the setup, and this command applies it. It asks for your `sudo` password. It needs the Bitwarden token in `~/.config/credstore.encrypted/bws-token`. Add `--dry-run` to see the changes first.

Then open a new shell.

## Daily use

1. Start Herdr, go to a project in your clone, for example `code/gpu-inference`, and type `claude`. It starts in the same folder of `~/agents/engineersdaybook`.
2. Get its work with `git fetch` and `git switch <branch>` in your clone, or read the PR.

Each project has a `mise.toml` with all its tools. The agent has its own copy of the tools. In its first session in a project, type `! mise install`.

**Traps:**

- Do not run `git`, and do not open an editor, in `~/agents`. The agent can write a git config there that starts a program as your user.
- Read a changed `mise.toml` before you run `mise trust`.
- Code of the agent that you pull and run has your full access. Read the diff first.

## Change a setting

Edit the file here, then run `mise -C .dev bootstrap` again. For `proxy/agent.yaml`, `mise -C .dev run proxy` is sufficient. It needs no password.

| To | Edit |
|---|---|
| allow a host | `proxy/agent.yaml` |
| add an MCP server | `claude/mcp.json` |
| change a rule | `claude/managed-settings.json` |
| let the agent open a folder | `agent/nono.json` |

Only the agent gets the servers in `mcp.json`, and it gets no others. `managed-settings.json` applies to each Claude Code session on this machine, also to your own.

## AWS

The agent can read S3, IAM, EC2 and EKS in `us-east-1`, with the role `sandbox-readonly`. The proxy signs each request and renews the role. The secret `AGENT_AWS_CONFIG` in Bitwarden has the key of an IAM user that can only take the role. Without it, only the AWS calls fail:

```ini
[default]
region = us-east-1
role_arn = <the ARN of the role>
source_profile = key
[profile key]
aws_access_key_id = <the ID of the key>
aws_secret_access_key = <the secret key>
```

- **Trap:** the role has `ReadOnlyAccess`. The agent can read each S3 object in the account, also a Terraform state.
- **To add a service,** add its host to `proxy/agent.yaml`.
- **A change in AWS** is your work, with your own profile.

## The test cluster

Each project that needs a cluster has its own `k3d.yaml` in `code/<project>/`. You create the cluster, and k3d runs k3s in rootless Podman. This setup installs only Podman.

- **A new `k3d.yaml`:** start from [the last version of `.dev/cluster/k3d.yaml`](https://github.com/raghav19/engineersdaybook/blob/08177729388bbb2aa167afa46ca94203d3dc9c55/.dev/cluster/k3d.yaml). Its comments have the traps of rootless Podman. k3d also needs the variables `DOCKER_HOST` and `DOCKER_SOCK` from the [`setup.toml` of that folder](https://github.com/raghav19/engineersdaybook/blob/08177729388bbb2aa167afa46ca94203d3dc9c55/.dev/cluster/setup.toml).
- **Web UIs:** make an Ingress for the host `<name>.localhost`, and open `http://<name>.localhost:<web port>`.
- **A local image:** `podman save <image> | podman exec -i <node> ctr -n k8s.io images import -`. `k3d image import` does not work with a rootless socket.
- **The agent** has no access to the cluster, the web UIs or Podman.
- **Trap:** Podman permits 2048 processes in a container. For a large stack, set `pids_limit` in `~/.config/containers/containers.conf`.

## Uninstall

```bash
mise -C .dev bootstrap services remove agent-proxy
sudo rm -r /usr/local/lib/dev-agent /etc/claude-code
rm ~/.config/mise/conf.d/dev-agent.toml
```
