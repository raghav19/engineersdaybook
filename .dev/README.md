# The agent on the host

Claude runs on your machine, in nono, in its own clone. iron-proxy is its only way out. This folder is the whole setup. You edit it here, and one command applies it. The files go to folders that only root can change.

```text
.dev/
├── mise.toml       # the full setup: programs, packages, files and services
├── install.sh      # the root part: copies the files below and starts the proxy
├── agent/          # how Claude starts, what it can open, and the view of its changes
├── claude/         # the rules and the MCP servers of Claude
├── claude-hooks/   # commit-on-stop: commits the work at the end of each turn
├── git/config      # the bot name of the agent, and prek at each commit
├── proxy/          # the allowed hosts and the tokens
└── cluster/        # the disposable k3d cluster
```

## Install

```bash
mise trust .dev && mise -C .dev bootstrap
```

`mise.toml` declares the setup, and this command applies it. It asks for your `sudo` password. It needs the Bitwarden token in `~/.config/credstore.encrypted/bws-token`. Add `--dry-run` to see the changes first.

Then open a new shell, and reload Herdr with `herdr server reload-config`.

## Daily use

1. Start Herdr, go to a project in your clone, for example `code/gpu-inference`, and type `claude`. It starts in the same folder of `~/agents/engineersdaybook`.
2. To see its changes live, press `prefix+alt+g`. lazygit opens in the same sandbox, and stays in the left sidebar of Herdr as `agent changes`. For a worktree, press `2`, then `]`, select it and press the space bar.
3. Get its work with `git fetch` and `git switch <branch>` in your clone, or read the PR.

Each project has a `mise.toml` with all its tools. The agent has its own copy of the tools. In its first session in a project, type `! mise install`.

**Traps:**

- Do not run `git`, and do not open an editor, in `~/agents`. The agent can write a git config there that starts a program as your user.
- Read a changed `mise.toml` before you run `mise trust`.
- Code of the agent that you pull and run has your full access. Read the diff first.

## Change a setting

Edit the file here, then run `mise -C .dev bootstrap` again.

| To | Edit |
|---|---|
| allow a host | `proxy/agent.yaml` |
| add an MCP server | `claude/managed-mcp.json` |
| change a rule | `claude/managed-settings.json` |
| let the agent open a folder | `agent/nono.json` |

The two files in `claude/` apply to each Claude Code session on this machine, also to your own. Only the servers in `managed-mcp.json` load.

## The test cluster

k3d runs k3s in rootless Podman. In `.dev/`, where mise points k3d to Podman:

```bash
k3d cluster create -c cluster/k3d.yaml    # the context is k3d-test
k3d cluster delete test
```

- **Web UIs:** make an Ingress for the host `<name>.localhost`, and open `http://<name>.localhost:8080`.
- **A local image:** `podman save <image> | podman exec -i k3d-test-server-0 ctr -n k8s.io images import -`. `k3d image import` does not work with a rootless socket.
- **The agent** has no access to the cluster, the web UIs or Podman.
- **Trap:** Podman permits 2048 processes in a container. For a large stack, set `pids_limit` in `~/.config/containers/containers.conf`.

## Uninstall

```bash
sudo systemctl disable --now agent-proxy agent-secrets
sudo rm -r /usr/local/lib/dev-agent /etc/claude-code /etc/systemd/system/agent-{proxy,secrets}.service
rm ~/.config/mise/conf.d/dev-agent.toml
```

Then remove the block `mise:dev-agent` from `~/.config/herdr/config.toml`.
