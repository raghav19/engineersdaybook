# The agent on the host (trial)

Claude runs on your machine, in nono, in its own clone. iron-proxy is its only way out. There is no container. The devcontainer still works, and this folder does not change it.

```text
.dev/
├── agent/     # starts Claude in nono
├── proxy/     # iron-proxy and its tokens, as system services
└── cluster/   # the disposable k3d cluster
```

## Daily use

1. Start Herdr and go to a project in your clone, for example `code/gpu-inference`.
2. Type `claude`. It starts in the same folder of the agent's clone, `~/agents/engineersdaybook`.
3. Get its work with `git fetch` and `git switch <branch>` in your clone, or read the PR.

**Trap:** do not run `git`, and do not open an editor, in `~/agents`. The agent can write a git config there that starts a program as your user.

## Tools

Each project has a `mise.toml` with all its tools. You run `mise install` in the folder once. The agent reads your installed tools, and installs a missing one in its own home.

**Trap:** when you pull a changed `mise.toml`, read the change before you run `mise trust`.

## The test cluster

```bash
docker volume create k3d-test-store          # once: the images stay here
k3d cluster create -c .dev/cluster/k3d.yaml    # the context is k3d-test
k3d cluster delete test
```

The API is on `127.0.0.2:6443` and the web port is `http://127.0.0.2:8080`. The agent has no access to the cluster.

**Trap:** make the volume before the first cluster. k3d deletes a volume that it made itself.

## Install

1. Install nono and iron-proxy: `mise use -g "github:nolabs-ai/nono@0.84"` and `mise install "github:ironsh/iron-proxy@0.61.0"`.
2. Make the agent's folders and its clone:

   ```bash
   mkdir -p ~/agents/home/.claude ~/agents/tmp
   git clone https://github.com/raghav19/engineersdaybook ~/agents/engineersdaybook
   ```

3. Encrypt the Bitwarden token again, for the system service:

   ```bash
   sudo mkdir -p /etc/credstore.encrypted
   systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - |
       sudo systemd-creds encrypt --name=bws-token - /etc/credstore.encrypted/bws-token
   ```

4. Install the proxy: `sudo .dev/proxy/install.sh`. Run it again after a change of `.devcontainer/policy/agent.yaml`.
5. Add the alias to `~/.config/mise/config.toml`:

   ```toml
   [shell_alias]
   claude = "HERDR_AGENT=claude ~/Projects/engineersdaybook/.dev/agent/claude"
   ```

## What protects you

| Part | Effect |
|---|---|
| `agent/nono.json` | The agent opens only `~/agents` and your installed tools. It has no direct Internet, no Docker socket and no systemd. |
| `proxy/agent-proxy.service` | Allows the hosts of `.devcontainer/policy/agent.yaml` and changes each placeholder to the real token. |
| `proxy/agent-secrets.service` | Keeps the tokens in RAM. Only the user `agent-proxy` can read them. |

**What it does not stop:** code of the agent that you pull and run has your full access. Read the diff first.

## Not in the trial yet

The Claude hooks, permission rules, plugins and MCP servers of the devcontainer, the bot name and the hooks of git, AWS, and Qwen Code.
