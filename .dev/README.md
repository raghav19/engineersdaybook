# The agent on the host

Claude runs on your machine, in nono, in its own clone. iron-proxy is its only way out. This folder is the whole setup. You edit it here, and `sudo .dev/install.sh` copies it to folders that only root can change.

```text
.dev/
├── install.sh      # copies the files below and starts the proxy
├── mise.toml       # the programs: nono, iron-proxy, bws, jq, k3d
├── agent/          # how Claude starts, and what it can open
├── claude/         # the rules and the MCP servers of Claude
├── claude-hooks/   # commit-on-stop: commits the work at the end of each turn
├── git/            # the bot name and the git hooks of the agent
├── proxy/          # the allowed hosts and the tokens
└── cluster/        # the disposable k3d cluster
```

## Install

1. Get the programs: `mise trust .dev && mise -C .dev install`.
2. Make the clone of the agent:

   ```bash
   mkdir -p ~/agents/home/.claude ~/agents/tmp
   git clone https://github.com/raghav19/engineersdaybook ~/agents/engineersdaybook
   ```

3. Encrypt the Bitwarden token for the system service:

   ```bash
   sudo mkdir -p /etc/credstore.encrypted
   systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - |
       sudo systemd-creds encrypt --name=bws-token - /etc/credstore.encrypted/bws-token
   ```

4. Run `sudo .dev/install.sh`.
5. Add the alias to `~/.config/mise/config.toml`:

   ```toml
   [shell_alias]
   claude = "HERDR_AGENT=claude /usr/local/lib/dev-agent/agent/claude"
   ```

## Daily use

1. Start Herdr, go to a project in your clone, for example `code/gpu-inference`, and type `claude`. It starts in the same folder of `~/agents/engineersdaybook`.
2. Get its work with `git fetch` and `git switch <branch>` in your clone, or read the PR.

Each project has a `mise.toml` with all its tools. The agent has its own copy of the tools. In its first session in a project, type `! mise install`.

**Traps:**

- Do not run `git`, and do not open an editor, in `~/agents`. The agent can write a git config there that starts a program as your user.
- Read a changed `mise.toml` before you run `mise trust`.
- Code of the agent that you pull and run has your full access. Read the diff first.

## Change a setting

Edit the file here, then run `sudo .dev/install.sh` again.

| To | Edit |
|---|---|
| allow a host | `proxy/agent.yaml` |
| add an MCP server | `claude/managed-mcp.json` |
| change a rule | `claude/managed-settings.json` |
| let the agent open a folder | `agent/nono.json` |

The two files in `claude/` apply to each Claude Code session on this machine, also to your own. Only the servers in `managed-mcp.json` load.

## The test cluster

```bash
docker volume create k3d-test-store          # once: the images stay here
k3d cluster create -c .dev/cluster/k3d.yaml  # the context is k3d-test
k3d cluster delete test
```

The API is on `127.0.0.2:6443` and the web port is `http://127.0.0.2:8080`. The agent has no access to the cluster. Make the volume first: k3d deletes a volume that it made itself.

## Uninstall

```bash
sudo systemctl disable --now agent-proxy agent-secrets
sudo rm -r /usr/local/lib/dev-agent /etc/claude-code /etc/systemd/system/agent-{proxy,secrets}.service
```
