# Agent Sandbox

A sandbox for AI agents. It runs Claude Code and Qwen Code in a hardened Docker container. Inside it, [nono](https://nono.sh) runs each agent with access only to the paths of its profile: [The agent in nono](#the-agent-in-nono). The devcontainer CLI starts the agent container and its proxy from `compose.yaml`.

## The problem

You let a coding agent work on your repository. The agent has three abilities. They are dangerous together:

- **Untrusted content.** The agent reads text that you did not write: web pages, issues, packages and code.
- **Private data.** The agent reaches your repository, your files and your tokens.
- **Outside communication.** The agent can send data to an outside host with a `git push`, an API call or a web request.

A prompt injection hides an instruction in the text that the agent reads. A fooled agent then runs commands with your rights. Simon Willison calls this combination the [lethal trifecta](https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/). A filter that stops most attacks is not enough, because one missed attack is enough.

Such attacks already happened: [agent-sandbox-incidents](../docs/research/agent-sandbox-incidents.md) lists four cases, with what limits each one here.

Checks inside the agent fail too. The Claude Code [security advisories](https://github.com/anthropics/claude-code/security/advisories) list three allowlist bugs that could leak data: CVE-2025-55284, CVE-2026-24052 and CVE-2026-54316. So this sandbox puts the gate in a separate container.

## The solution

The sandbox keeps the agent useful and limits what a fooled agent can do. It has one step for each ability:

| Ability | What the sandbox does |
|---|---|
| Private data | The agent works in a private clone. It holds placeholders, not real tokens. The real tokens stay in the agent proxy. |
| Untrusted content | The sandbox cannot stop it, because the agent must read. The other two steps limit the damage. |
| Outside communication | The agent is on an internal Docker network with no route out. The only address that it can reach is the agent proxy. The proxy allows listed hosts, methods and paths, and it refuses private addresses, except the Docker networks for the k3s API ([Read the cluster](#read-the-cluster)). An unlisted host gets 403. You add a host with one command: [Allow a host](#allow-a-host). |

The [sandbox of Claude Code](https://www.anthropic.com/engineering/claude-code-sandboxing) uses the same idea: a proxy outside the sandbox is the only way out, and it enforces approved domains.

### How to design an agent sandbox

An agent sandbox has six concepts. Use the diagram as a checklist when you build a sandbox.

![How to design an agent sandbox](docs/diagrams/concepts.svg)

This sandbox applies each concept as follows:

| Concept | This sandbox |
|---|---|
| 1 The wall | A Docker container on `runc`. The root file system is read-only. The container has no capabilities. Inside it, nono limits each agent to the paths, sockets and processes of its profile. |
| 2 Workspace | A private clone of the repo. The `.git` folder of your checkout is a read-only mount. |
| 3 Network gate | An internal Docker network leads only to the agent proxy. The proxy allows listed hosts, methods and paths, and it refuses private addresses, except the Docker networks for the k3s API ([Read the cluster](#read-the-cluster)). An unlisted host gets 403. |
| 4 Key holder | Bitwarden Secrets Manager, outside the host, holds the real tokens. `init.sh` gets them into `$XDG_RUNTIME_DIR/sandbox-secrets`, a tmpfs, and the agent proxy swaps a placeholder for the real token. |
| 5 Saved state | The volume `sandbox-home` keeps the clone, the logins and the histories. Herdr restores the panes. |
| 6 You | You approve tool calls in Claude Code and follow the panes in Herdr and the audit log. `docker compose -p sandbox stop` stops the sandbox. Each task has its own worktree and branch. |

## What is out of scope

The sandbox limits what a fooled agent can do. Other layers handle the rest. These risks are out of scope:

| Risk | Who handles it |
|---|---|
| A prompt injection changes what the agent tries to do | The model and the client. The sandbox limits only the damage. |
| A tool of the MCP server writes outside this repository | The central MCP gateway. The proxy does not read MCP calls. |
| A write goes to `main` | Branch protection on GitHub. A rule in the proxy cannot see the branch. |
| A token has more scope than the agent needs | The scope of the token. Use a fine-grained token for one repository. |
| A pushed branch holds bad code | You. Read the diff before you merge or check it out. Read the agent config files too: `.claude/`, `.vscode/tasks.json` and `.zed/`. |
| Data leaves through a listed host | The allowlists. Keep them short, and add a host only when the agent needs it. |

The sandbox has three limits of its own:

- The proxy reads every request of the agent. A bug in the proxy can expose the real tokens.
- The container shares the host kernel. A kernel bug can give an attacker your host user and the real tokens.
- nono does not cover a file that the agent writes and you later run: the prek config and `.git/config` of the clone. Read them in each diff.

## How it works

[![The agent sandbox and its proxy](docs/diagrams/architecture.png)](docs/diagrams/architecture.svg)

The numbers follow one session:

1. `init.sh` gets the API tokens from Bitwarden.
2. `init.sh` writes a new CA, the tokens and a key for the reload API into `$XDG_RUNTIME_DIR/sandbox-secrets`.
3. The proxy reads the CA and the tokens at `/run/secrets`. The agent reads only `ca.crt`.
4. `lifecycle/on-create.sh` clones the repo into the volume `sandbox-home`.
5. You open Herdr in the agent with `devcontainer exec`. `claude` starts the agent in nono.
6. A tool sends each request to the proxy through `HTTPS_PROXY`.
7. The proxy checks the request, swaps the placeholder for the token, and sends the request out on the network `default`.

Each container runs on `runc`, the Docker default. The allowed hosts are in `policy/agent.yaml`.

More detail:

- [Networking](docs/networking.md): the networks, the addresses and the blocked routes.
- [Flows](docs/flows.md): the start, the image update and each request.
- [Security controls](docs/security-controls.md): the controls of each container.
- [nono](docs/nono.md): what nono is and how it limits each agent.
- [ADR 0003](docs/adr/0003-nono-on-runc.md): why nono on `runc` replaces gVisor.
- [ADR 0005](docs/adr/0005-host-buildkit-for-your-shell.md): host BuildKit for your shell, and why the agents cannot use it.
- [ADR 0006](docs/adr/0006-rootless-docker.md) and [ADR 0009](docs/adr/0009-rootless-docker-again.md): why the sandbox moves to rootless Docker, and why not to rootless Podman.
- [Host setup](docs/host-setup.md): the one-time host setup for rootless Docker, with a command and a check for each step.

### Files

A file in `agent/` goes into the agent image. Every other file stays in your checkout: it runs on your host, or a container mounts it read-only.

```text
.devcontainer/
├── devcontainer.json    # run config of the agent: VS Code and Zed read this file
├── init.sh              # host: a new CA, the API tokens and the reload key in a tmpfs, for a new proxy.
│                        #   The service secrets-cleanup of compose.yaml deletes them at stop
├── compose.yaml         # the containers, the networks, the limits and the mounts
├── policy/
│   ├── agent.yaml       # agent proxy: allowlist, path rules, token swap, AWS signing
│   └── aws-config       # agent proxy: credential_process reads the file of `just aws-creds`
├── lifecycle/           # on-create.sh, a read-only mount in the agent
├── configs/             # tool and agent settings, a read-only mount in the agent
│   ├── bws.toml         # init.sh, on the host: bws saves no login state
│   ├── nono-agent.json  # nono profile of the agents
│   ├── git-hooks/       # read-only git hooks: core.hooksPath
│   └── claude-hooks/    # Claude Code hooks of managed-settings.json: prek on Stop and on a .tf edit, ask before a hook skip, deny a delete
└── agent/               # the agent image. Its git tree sha and the blob sha of devcontainer.json make the image tag.
    ├── Dockerfile
    └── tools/*.toml         # the tools that mise installs
```

A change outside `agent/` needs a restart of the sandbox: [Restart the sandbox](#restart-the-sandbox). The exception is a new host: [Allow a host](#allow-a-host). A change in `agent/` needs a new image, a push and a new pin in `compose.yaml`. See [Update the agent image](#update-the-agent-image).

`devcontainer.json` is the single config: it runs the agent (VS Code and Zed auto-detect it). The lifecycle hooks run the scripts from the read-only mount of `lifecycle/`, so a change of a script needs no new image.

## Prerequisites

This is a personal setup.

What the setup assumes:

- The image registry is `ghcr.io`. The secret manager is Bitwarden Secrets Manager.
- The Bitwarden project holds `GH_APP_AGENT_PRIVATE_KEY`, `CLAUDE_CODE_OAUTH_TOKEN`, `QWEN_API_KEY` and `GITHUB_TOKEN`. `GITHUB_TOKEN` has the scope `write:packages`.
- The GitHub App `engineersdaybook-agent` is installed on this repository only. `GH_APP_AGENT_PRIVATE_KEY` is its private key. `init.sh` and the systemd user timer `sandbox-gh-app-token.timer` run `gh-app-token.sh`. The script makes a token that lives 1 hour, so the agent pushes and opens pull requests as `engineersdaybook-agent[bot]`. The key stays on the host, and only the token goes to the proxy.
- You have the access token of a machine account that can only read that project.
- The host is Arch Linux with a systemd user manager.
- The host has 6.5 GB of free memory: 6 GB for the agent sandbox and 256 MB for the proxy.

For another registry or secret manager, change `policy/agent.yaml`, `init.sh` and the commands in [Update the agent image](#update-the-agent-image).

Do these steps once, in your main checkout.

1. **Docker Engine** with Compose and buildx: [install](https://docs.docker.com/engine/install/), then [the post-install steps for Linux](https://docs.docker.com/engine/install/linux-postinstall/). The sandbox moves to rootless Docker: [Install rootless Docker](#install-rootless-docker).
2. **mise**: [getting started](https://mise.jdx.dev/getting-started.html). Then run `mise install` in the repo.
3. **acl and openssl**: the Arch packages `acl` and `openssl`.
4. **Bitwarden token**, encrypted with systemd-creds. `systemd-creds --user` binds the file to this host and your user. Each process of your host user can decrypt it. Run this in a host terminal, in the repo:

   ```shell
   f=~/.config/credstore.encrypted/bws-token && mkdir -p "${f%/*}"
   read -rsp 'Bitwarden access token> ' t && echo
   printf %s "$t" | systemd-creds --user encrypt --name=bws-token - "$f" && chmod 0400 "$f"
   unset t
   ```

   To change the token, delete the file, then run these commands again.

5. **ghcr.io login**, with a GitHub token that has `read:packages` and `write:packages`:

   ```shell
   docker login ghcr.io -u <github-user>
   ```

## Install rootless Docker

The Docker daemon runs as your user, not as root. If the agent escapes its container, it is a host uid that owns no file. Rootful Docker runs next to it during the move, and stays the default until you select the context `rootless`.

Run this in your main checkout:

```shell
sudo pacman -S --needed docker docker-compose docker-buildx rootlesskit passt
mkdir -p ~/.local/bin ~/.config/systemd/user ~/.config/docker
curl -fsSLo ~/.local/bin/dockerd-rootless.sh https://raw.githubusercontent.com/moby/moby/docker-v29.10.1/contrib/dockerd-rootless.sh
echo "200203633806081a401e60aefdf68a8fa73fc7dc80aa854c52a69d47710a3488  $HOME/.local/bin/dockerd-rootless.sh" | sha256sum -c && chmod 0755 ~/.local/bin/dockerd-rootless.sh
ln -s "$PWD/.devcontainer/host/systemd/user/docker.service" ~/.config/systemd/user/
ln -s "$PWD/.devcontainer/host/docker/daemon.json" ~/.config/docker/
systemctl --user daemon-reload && systemctl --user enable --now docker.service
docker context create rootless --docker "host=unix://$XDG_RUNTIME_DIR/docker.sock"
```

Check: `docker --context rootless info` shows `rootless` in `Security Options`.

Do not select the context yet: the sandbox supports rootless Docker after #832 and #797. The checks, the volume copy, the switch, k3d and the way back are in [Host setup](docs/host-setup.md).

## Quick start

Run these commands in your main checkout. `init.sh` runs first: it gives a new proxy a new CA and its tokens.

```shell
devcontainer up --workspace-folder .              # pull the agent image if needed, then start the agent and its proxy
devcontainer exec --workspace-folder . herdr      # open Herdr, a terminal workspace manager
```

`docker compose -p sandbox ps` then shows three services: `secrets-cleanup`, `proxy` and `agent`.

A close of the VS Code window stops the sandbox. Run `devcontainer up` again, then open an editor: [Edit in VS Code](#edit-in-vs-code) or [Edit in Zed](#edit-in-zed).

## The agent in nono

Your shell, VS Code and Herdr run in the container as user `agent`. Each AI agent runs inside [nono](https://nono.sh/docs), a process sandbox. The agent can use only what the profile `configs/nono-agent.json` lists. Everything else gets `Permission denied`. A primer with a diagram is in [nono](docs/nono.md).

| Part | What it does |
|---|---|
| `[shell_alias]` in `agent/tools/agents.toml` | `claude` and `qwen` run the agent with `nono run --profile /run/sandbox/configs/nono-agent.json --allow-cwd`, in a parent `sh` ([Herdr](#herdr)). Each interactive shell loads the aliases, also in a Herdr pane and in `herdr agent start`. |
| `filesystem` in the profile | The agent writes the clone, the worktrees, its own state and `/tmp/agent`. It reads `/opt` and `/run/sandbox`. nono always denies SSH keys, credentials, shell configs and shell history. |
| `af_unix_mediation` in the profile | The agent cannot connect to a Unix socket outside the profile: the SSH agent, `git.sock`, the VS Code sockets and the BuildKit socket. This check is not a kernel wall: [ADR 0005](docs/adr/0005-host-buildkit-for-your-shell.md). |
| `filesystem.deny` in the profile | The agent cannot read `/run/buildkit` (the BuildKit socket), `~/.docker` or `DOCKER_CONFIG` (`~/.config/docker`). |
| `signal_mode` in the profile | The agent can signal only its own processes. |
| `environment.set_vars` in the profile | The agent gets its own `TMPDIR`, mise cache, mise state and prek folder. It cannot change the mise trust or the git hook programs of your shell. Its `EDITOR` is `nano`, because it cannot reach VS Code. `PLUGIN_UNIX_SOCKET_DIR` puts the plugin sockets of Terraform and tflint in `/tmp/agent/cc-socks`, the only folder where the agent can bind a socket. |

The agent holds the same placeholder tokens as your shell. Its requests go through the same proxy.

The profile has no `network` key, so nono does not limit TCP or UDP:

- The agent can listen on a port. A server or a test of the agent can use `localhost`.
- The agent can connect to each port in the container, for example a server that you start or the VS Code Server.
- The internal network limits the addresses. The agent reaches the Internet only through the proxy: [Networking](docs/networking.md).
- To limit TCP to the proxy port again, add `"network": { "connect_port": [18080] }`. The facts are in [nono-tcp-port-rules](../docs/research/nono-tcp-port-rules.md).

When the agent gets `Permission denied` for a path that it needs:

1. Read the path in the message of nono.
2. Add the path to `allow` (read and write) or `read` in `configs/nono-agent.json`. Grant the smallest folder. nono refuses a folder that holds one of its denied paths, for example all of `~/.config`.
3. Start the agent again. The profile is a read-only mount, so you do not restart the container.

Grant no file that your own shell runs, for example `~/.bashrc`. Grant no socket of Herdr or VS Code: through it, the agent can type commands into your terminals. In each case the agent could run code outside nono. Two more settings close the same gap for the clone:

- `core.hooksPath` points git to the read-only hooks in `configs/git-hooks/`.
- `MISE_PARANOID` makes mise trust a config by its content. After an agent edits a `mise.toml`, run `mise trust` again.

### Herdr

Herdr runs outside nono and shows the state of each agent. Three settings apply:

| Setting | Where | Why |
|---|---|---|
| A parent `sh` with `HERDR_AGENT`, which ends with `exit $?` | `agent/tools/agents.toml` | Herdr cannot read the environment of nono, so `sh` tells it which agent runs. `exit $?` keeps `sh` as the parent. |
| No Herdr socket and no `~/.config/herdr` | `configs/nono-agent.json` | The socket has the full Herdr API with no check of the caller. The folder holds session snapshots and logs. |
| `resume_agents_on_restore = false` | `configs/herdr-config.toml` | Herdr resumes an agent with a plain `claude --resume`, which can skip the alias. After a server restart, start the agent again. |

Worktrees:

- An agent uses `git worktree add` under `~/engineersdaybook.worktrees/`, the folder that VS Code uses for its own worktrees.
- VS Code shows each worktree in the Source Control Repositories view. `devcontainer.json` turns on this view with `scm.repositories.explorer`.
- A worktree inside `.git/` shows as the clone. To move an old worktree, run `git worktree move <old path> ~/engineersdaybook.worktrees/<slug>` outside nono. The facts are in [vscode-git-worktrees](../docs/research/vscode-git-worktrees.md).
- A `herdr` command that talks to the server, for example `herdr worktree create`, fails in nono. Keep the Claude integration of Herdr uninstalled: its hook needs the socket. The facts are in [herdr-with-nono](../docs/research/herdr-with-nono.md).

### Limits

A plain `/opt/mise/shims/claude` runs outside nono. Start the agents with `claude` and `qwen`. The measurements and the tests are in [agent-sandbox-nono-for-claude](../docs/research/agent-sandbox-nono-for-claude.md).

### Start time

Claude shows its prompt about 0.2 to 0.6 s later in nono. The numbers and the causes are in [agent-sandbox-startup-time](../docs/research/agent-sandbox-startup-time.md).

## Edit in VS Code

VS Code attaches to the agent container directly. All tools, extensions and the VS Code Server live in the same container, outside nono.

In a VS Code terminal, `EDITOR` is `code --wait`. Other shells use `nano`.

Dev Containers forwards your SSH agent into the container. It also copies `~/.gitconfig` with a git credential helper. `compose.yaml` clears all git credential helpers, so git uses only the placeholder token. The proxy swaps it for the real token on the way out. nono keeps the AI agents away from the forwarded sockets. An extension runs outside nono and can reach the IDE on your host.

VS Code runs on the machine that runs Docker. Install the Microsoft build of VS Code with the extension Dev Containers. Dev Containers refuses a Code - OSS build.

Start the sandbox first ([prerequisites](#prerequisites)), because the clone must exist. Then:

1. Set the VS Code settings below.
2. Open the folder of your checkout in VS Code. Run `Dev Containers: Reopen in Container`. VS Code auto-detects `devcontainer.json` and attaches to the agent.
3. Run Herdr in a terminal: `herdr`.

VS Code attaches to the agent container. A close of the VS Code window stops the sandbox and ends the agent sessions.

After you change the agent image, restart the sandbox to pick up the new image.

Image source. "Reopen in Container" and "Rebuild and Reopen in Container" both use the pinned image from `compose.yaml`. Neither command builds the Dockerfile. To test a local change of the Dockerfile: push the change, let the `publish-sandbox-image` workflow build and pin the new image, then reopen. [Update the agent image](#update-the-agent-image) says when the workflow runs.

VS Code settings. The repo cannot set them, because `devcontainer.json` reaches only the container. Set them in the User settings of VS Code:

| Setting | Value | Why |
|---|---|---|
| `dev.containers.copyGitConfig` | `false` | Stops the copy of your `~/.gitconfig` |
| `remote.autoForwardPorts` | `false` | A port opens in your browser only when you forward it |
| `task.allowAutomaticTasks` | `"off"` | A `folderOpen` task in a folder of the agent never runs. The attack of 2026-04 used one |
| `security.workspace.trust.enabled` | `true` | Keeps Restricted Mode for a folder that you did not trust |
| `extensions.autoUpdate` | `false` | An extension changes only with a new image |

Extensions. VS Code installs them at first attach through the proxy, which allowlists the Marketplace hosts (`marketplace.visualstudio.com`, `*.gallery.vsassets.io`, `update.code.visualstudio.com`, and reads only on `*.gallerycdn.vsassets.io`):

- The list is `customizations.vscode.extensions` in `devcontainer.json`. It is the only list.
- To add, delete or update an extension, edit the list in `devcontainer.json`. Then make a new agent container: [Restart the sandbox](#restart-the-sandbox). `lifecycle/on-create.sh` deletes the machine settings file, so VS Code writes the settings and installs the extensions again. A change that you make by hand in the remote settings of the container is lost then. CI builds a new image for each change of `devcontainer.json`.

The attach checks are in [agent-sandbox-devcontainer-spike](../docs/research/agent-sandbox-devcontainer-spike.md#vs-code-attach-checks).

Limits:

- A forwarded port shows a page of the agent in your browser. That page can call any host. Forward only a server that you started.
- The Markdown preview loads remote `https` images from your host, outside the proxy. Read the image URLs in a diff before you open the preview.
- A trusted VS Code extension can run code in the agent container. The agent has proxy-mediated network access and placeholder tokens that the proxy swaps.

## Edit in Zed

Zed opens the same sandbox as VS Code. Use either editor. Zed must run on the machine that runs Docker. Zed `v1.32.0` cannot open a dev container over SSH: [#59500](https://github.com/zed-industries/zed/issues/59500). The facts are in [zed-dev-containers](../docs/research/zed-dev-containers.md).

1. Open the folder of your checkout in Zed. Choose "Open in Container". Zed runs `init.sh`, starts the Compose project `sandbox`, and attaches to the agent. The step is complete when the terminal of Zed shows `/home/agent/engineersdaybook`.
2. Run Herdr in a terminal: `herdr`.

Zed settings and panels:

- This repo holds no Zed settings. Put them in `~/.config/zed/settings.json` on the host. The Zed window runs on the host and reads only that file. The facts are in [zed-dev-containers](../docs/research/zed-dev-containers.md#where-each-zed-setting-takes-effect-added-on-2026-12-10).
- `customizations.zed` in `devcontainer.json` holds only the extension list. Zed updates each extension when it starts.
- The panel buttons are in the status bar. To see the changes of an agent worktree, open the worktree picker in the title bar, then the git panel (`Ctrl+Shift+G`).

Limits:

- A change to `devcontainer.json` does not reach the open container. Delete the agent container and open the folder again.
- A trusted `.zed/settings.json` can start any program as a language server, outside nono. Read `.zed/` in a diff of an agent before you open its worktree.
- Zed copies the extensions from your machine into the agent. An extension runs in the agent container, outside nono.

## Review in TTT

TTT is a terminal editor in the image. Use it to review the changes of an agent worktree. It runs outside nono.

1. In the Herdr sidebar, open the worktree of the agent.
2. Press `prefix+t`. TTT opens in a new tab, in that worktree. In a shell outside Herdr, run `ttt <path of the worktree>`.
3. Open the Changes panel of TTT to see the diff.

`agent/ttt-settings.json` sets the language servers and the formatters:

| Files | Language server | Formatter |
|---|---|---|
| `.py`, `.pyi` | `ty server` | `ruff format` |
| `.sh`, `.bash` | `bash-language-server` | `shfmt` |
| `.md` | `marksman` | none |
| `.yaml`, `.yml` | `yaml-language-server` | `yamlfmt` |
| `.tf`, `.tfvars` | `terraform-ls` | `terraform-ls` (`terraform fmt`) |
| `justfile` | none, syntax colors only | none |

To see a Markdown file as rendered text, run **Toggle Markdown Preview** from the command palette (`Ctrl+P`).

Limits:

- TTT runs one language server for each language. The Python server is ty, for go to definition and types. Ruff lint findings show only in the prek hooks.
- TTT runs outside nono, and an agent can write each file of its worktree. TTT loads a plugin from `plugins/<name>/` in the folder that it opens, but asks first. Choose Cancel for a plugin that you did not add. The debugger starts the programs of `.ttt/launch.json` or `.vscode/launch.json`. Read these files in the diff before you start the debugger.
- Format on save is on. If you save a file during a review, the formatter can change it.
- `lifecycle/on-create.sh` copies the settings file at each new container. A change that you make in the settings editor of TTT is lost then. To keep a change, edit `agent/ttt-settings.json`.

The facts are in [ttt-2-worktree-review](../docs/research/ttt-2-worktree-review.md).

## Update the agent image

A merge that changes `agent/` starts the workflow `publish-sandbox-image`. It also runs each Monday, so the fuzzy versions in `agent/tools/` (for example `claude = "2.1"`) get the new releases. It builds the image, pushes it, and opens a PR on the branch `pin-sandbox-image` that pins the new digest in `compose.yaml`. One PR stays open: a new run updates it. Merge that PR, then [restart the sandbox](#restart-the-sandbox). The steps below do the same by hand.

1. Commit your change of `agent/` and `devcontainer.json`. The tag comes from the git tree sha of `agent/` and the blob sha of `devcontainer.json`. The command stops if either has changes that are not committed.

2. Build, push and pin, in one command. It builds the image, pushes the image and its layer cache, and writes the new digest into `compose.yaml`:

   ```shell
   cd "$(git rev-parse --show-toplevel)" \
     && { [ -z "$(git status --porcelain -- .devcontainer/agent .devcontainer/devcontainer.json)" ] || { echo "Commit agent/ and devcontainer.json first." >&2; false; }; } \
     && img=ghcr.io/raghav19/engineersdaybook/sandbox-dev \
     && tag=$(git rev-parse HEAD:.devcontainer/agent HEAD:.devcontainer/devcontainer.json | sha1sum | cut -c1-40) \
     && docker buildx build \
          -f .devcontainer/agent/Dockerfile \
          -t "$img:$tag" \
          --build-arg "TOOLS_WEEK=$(date -u +%G-W%V)" \
          --cache-from "type=registry,ref=$img:cache" \
          --cache-to "type=registry,ref=$img:cache,mode=max" \
          --output "type=image,push=true,compression=zstd,compression-level=9,force-compression=true,oci-mediatypes=true" \
          .devcontainer \
     && docker buildx imagetools inspect "$img:$tag" --format '{{.Name}}@{{.Manifest.Digest}}' \
     | yq -i '.services.agent.image = (load_str("/dev/stdin") | trim)' .devcontainer/compose.yaml \
     && git diff .devcontainer/compose.yaml
   ```

   `--output` pushes the image with zstd layers. Docker Engine 23 or later and containerd 1.5 or later can pull zstd layers.

   Review the diff and commit it.

3. Apply it: [Restart the sandbox](#restart-the-sandbox).

To test an image before the push, build it as CI does and load it into the local Docker:

```shell
img=ghcr.io/raghav19/engineersdaybook/sandbox-dev
tag=$(git rev-parse HEAD:.devcontainer/agent HEAD:.devcontainer/devcontainer.json | sha1sum | cut -c1-40)
docker buildx create --name ci-local --driver docker-container 2>/dev/null   # the driver of setup-buildx-action in CI
docker buildx build --builder ci-local -f .devcontainer/agent/Dockerfile -t "$img:$tag" \
  --build-arg "TOOLS_WEEK=$(date -u +%G-W%V)" --cache-from "type=registry,ref=$img:cache" --load .devcontainer
IMG="$img:$tag" yq -i '.services.agent.image = strenv(IMG)' .devcontainer/compose.yaml   # local only: do not commit
```

Then [restart the sandbox](#restart-the-sandbox). After the test, run `git restore .devcontainer/compose.yaml`.

## Build images in the sandbox

Your shell and the VS Code terminals build with `docker build`. `docker build` is a wrapper around buildx, and buildx runs the build in a rootless `buildkitd` on the host, through the remote driver. There is no Docker daemon in the container. The Docker CLI and buildx come from mise (`agent/tools/infra.toml`). The agents in nono cannot reach the socket: [ADR 0005](docs/adr/0005-host-buildkit-for-your-shell.md).

**Host prerequisite.** Run a rootless `buildkitd` on the host, so its socket is at `$XDG_RUNTIME_DIR/buildkit/buildkitd.sock`:

```shell
# Install: https://github.com/moby/buildkit/releases (buildkit-vX.Y.Z.linux-amd64.tar.gz) into ~/.local/bin
# Run it as a user service, so it starts at login and makes the socket:
systemctl --user enable --now buildkit.service   # from the rootless unit of the release (examples/systemd/user)
# Or run it by hand (keep it running):
rootlesskit buildkitd
```

**Rootless Docker.** The agent is host uid `100999`, not your user. A drop-in gives it access to the socket at each `buildkitd` start: [ADR 0006](docs/adr/0006-rootless-docker.md). Run this in a host terminal, in your main checkout:

```shell
ln -s "$PWD/.devcontainer/host/systemd/user/buildkit.service.d" ~/.config/systemd/user/buildkit.service.d
systemctl --user daemon-reload
systemctl --user restart buildkit.service
getfacl "$XDG_RUNTIME_DIR/buildkit" "$XDG_RUNTIME_DIR/buildkit/buildkitd.sock"   # both show user:100999
```

On rootful Docker, no process has uid `100999`, so the ACL has no effect. You can install it before the switch.

Then start or restart the sandbox. `init.sh` finds the socket and writes its folder into `.devcontainer/.env`. It needs `buildkitd` and `buildctl` on your PATH.

**Upgrade.** After you upgrade `buildkitd`, restart it: `systemctl --user restart buildkit.service`. The sandbox needs no restart. If you forget, `init.sh` stops the next sandbox start and tells you to restart it: [ADR 0005](docs/adr/0005-host-buildkit-for-your-shell.md).

**Build and push.** The remote driver cannot `--load` (no local daemon), and a `--push` would send the ghcr.io placeholder past the proxy. So build to a file, then push with `crane`, which goes through the proxy:

```shell
docker build --output type=docker,dest=~/.cache/img.tar .
crane push ~/.cache/img.tar ghcr.io/raghav19/<NAME>:<TAG>
```

The `RUN` steps and the base-image pull go from the host `buildkitd`, not through the proxy.

**Check it.** In a VS Code terminal, check that the builder runs, then run a sample build:

```shell
docker buildx inspect sandbox            # shows the remote driver, status running
printf 'FROM alpine:3.22\nRUN echo hello from buildkit > /h\n' > /tmp/Dockerfile.test
docker build -f /tmp/Dockerfile.test --output type=docker,dest=~/.cache/test.tar /tmp
crane validate --tarball ~/.cache/test.tar   # the tar is a valid image crane can push
```

In a `claude` session, `docker build` and a connect to the socket fail, because nono blocks the agent.

## Restart the sandbox

Run this on the host, in your main checkout. It applies an edit of `compose.yaml`, `devcontainer.json`, a policy, `init.sh` or a file in `lifecycle/` or `configs/`. It also applies a new agent image pin.

```shell
docker compose -p sandbox down && devcontainer up --workspace-folder .
```

`devcontainer up` alone keeps the old containers. In VS Code, "Dev Containers: Rebuild Container" does the same. The volumes `sandbox-home` and `sandbox-cache` stay, so the clone, the logins and the caches stay. A new host in `policy/agent.yaml` needs no restart: [Allow a host](#allow-a-host).

## Plugins

Herdr loads two plugins. `agent/Dockerfile` pins each to a commit. The plugins make no network call at run time.

| Plugin | What it does | How to use it |
|---|---|---|
| Token usage (`pseudovar.token-usage`) | Shows the tokens and the cost of each agent pane in the Herdr sidebar. It reads the logs of Claude Code. The cost is an estimate from list prices. | Press `prefix+u` for the dashboard. Run `tu report --month` for a table in the terminal. |
| TTT editor (`ttt.editor`, `eugenioenko/ttt@4a4913fc`, tag `v2.0.0`) | Opens TTT in a new tab, in the worktree of the active workspace. | Press `prefix+t`. Read [Review in TTT](#review-in-ttt). |

### Claude Code plugins

`agent/Dockerfile` installs and pins each plugin. `configs/managed-settings.json` enables each plugin and loads it from its folder in the image. Claude Code downloads no plugin.

| Plugin | What it does | How to use it |
|---|---|---|
| Ponytail (`ponytail`, v5.3.2, `DietrichGebert/ponytail@16352ac2`) | Makes Claude Code choose the smallest change that solves the task. It rejects extra features, abstractions and dependencies. | It is active for the whole session. Say "stop ponytail" or "normal mode" to end it. Run `/ponytail lite`, `/ponytail full` or `/ponytail ultra` to change the level. |
| TokenEconomizer (`tokeneconomizer`, v0.1.0, `microsoft/TokenEconomizer@747b8016`) | Cuts the token cost of a session. It adds short facts about the repository from earlier sessions. It leaves out tools that the sessions of the repository never use. It redirects a turn that is stuck in a failing loop. | Run `/tokeneconomizer:status` to see what it learned. Run `/tokeneconomizer:toolprune` to give back a tool that it left out. Run `/tokeneconomizer:config` to change its settings. |
| Mermaid render (`mermaid-render`, v0.4.0, `ejklock/claude-mermaid-render@ece658fe`) | Draws each closed `mermaid` fence of a reply as a text card in the terminal. It runs inside Claude Code and needs no image protocol. | Nothing to do. Open `/plugin`, select `mermaid-render` and choose Configure to change the theme. |

`agent/Dockerfile` holds the full commit SHA of each plugin.

Herdr passes only Kitty graphics, so the `image` mode of the plugin works only on a kitty or Ghostty host. Read [terminal-mermaid-rendering](../docs/research/terminal-mermaid-rendering.md).

## Claude Code settings

`configs/managed-settings.json` holds the security settings of Claude Code. `compose.yaml` mounts it read-only, so the agent cannot change it. Each setting, the case that it stops, and its gaps: [Claude Code settings](docs/security-controls.md#claude-code-settings).

## Read the cluster

The agent reads the k3s cluster through the agent proxy, with a placeholder token. The setup steps, the checks and the limits: [The k3s API](docs/networking.md#the-k3s-api).

## Use AWS

The agent runs the AWS CLI and the AWS MCP server (`aws-mcp`) through the agent proxy, with placeholder keys. The proxy signs each request again with your role credentials. After each sandbox start, run `just aws-creds` on the host. The setup steps, the checks and the limits: [The AWS API](docs/networking.md#the-aws-api).

## Allow a host

A call from the agent to a host that is not in `policy/agent.yaml` gets `403`. Do two steps on the host, in your main checkout:

1. Add the host under `domains` in `policy/agent.yaml`, for example `- docs.example.com`.
2. Call the reload API of the agent proxy, `POST /v1/reload`. The recipe `proxy-reload` in the `justfile` runs the call:

```bash
just proxy-reload
```

The proxy reads the file again and swaps in the new policy. The agent can retry at once. No container restarts. Flow: [Allow a host flow](docs/flows.md#allow-a-host-flow).

- The same two steps apply a wildcard, a path rule or any other edit under `transforms`.
- To see the hosts that the proxy blocked, run `docker logs sandbox-proxy-1 2>&1 | grep rejected_by | jq -r .host | sort -u`. Each blocked request has a `rejected_by` field ([audit log format](https://github.com/paradigmxyz/iron-proxy/blob/v0.61.0/README.md#audit-log-format)). Compare the list with the hosts that the agent asks for, and allow only the hosts that you approve.
- A broken edit gets `422`, and the old policy stays live.
- The call runs inside the proxy container, so the key stays in its environment. The port is `management_port` in the `justfile`. It must equal `management.listen` in the policy.
- The agent cannot make this call. The reload API listens on the loopback of the proxy container, and the proxy mounts `policy/` read-only.
- A host for research stays a local edit. Do not commit it, so that the list in git stays short and reviewed. To drop the host, run `git restore .devcontainer/policy/agent.yaml`, then the reload call. A host that a tool keeps needing goes into the list by a pull request.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `devcontainer up` stops at the start | Run `docker compose -p sandbox ps -a` and `docker compose -p sandbox logs proxy`. If the agent image is missing, see [Update the agent image](#update-the-agent-image). |
| The proxy log says `reading CA cert: open /run/secrets/ca.crt: no such file or directory` | A recreate of the containers ran `secrets-cleanup`, which deleted the files. Run `devcontainer up --workspace-folder .` again. |
| `bind source path does not exist: .../sandbox-secrets` | `init.sh` did not run. Start the sandbox with `devcontainer up`, not with `docker compose up`. |
| Compose cannot find `proxy.env` | `init.sh` skips a running proxy, so it wrote no key. [Restart the sandbox](#restart-the-sandbox). |
| `Failed to read encrypted credential data: No such file or directory` | The file `~/.config/credstore.encrypted/bws-token` is missing or unreadable. Do [step 4](#prerequisites) again. |
| `Failed to read encrypted credential data: Invalid argument` | `bws-token` is not a systemd-creds file. Delete it, then do [step 4](#prerequisites) again. |
| `init.sh` says `cannot open the Bitwarden token` | systemd-creds cannot decrypt the file, for example a file from another host or user. Read the systemd-creds error above it. Delete `~/.config/credstore.encrypted/bws-token`, then do [step 4](#prerequisites) again. |
| `init.sh` says `bws cannot read the secrets` | The access token is wrong or expired, or the file still holds the age-encrypted token of the old step 4. Delete `~/.config/credstore.encrypted/bws-token`, then do [step 4](#prerequisites) again with the new token. |
| `init.sh` says `Bitwarden has no secret <name>` | The Bitwarden project has no secret of that name. Add it, or change the names in `init.sh` and `policy/agent.yaml`. |
| `docker compose -p sandbox ps` shows the proxy as `unhealthy` | Run `docker logs sandbox-proxy-1`. The agent starts only after the proxy is healthy. |
| An AWS call in the agent gets `502` with `credential_unavailable`, or `ExpiredToken`. The AWS CLI shows `Unable to parse response ... invalid XML` above the JSON of the proxy. | The proxy has no role credentials, or they expired. Run `just aws-creds` on the host: [Use AWS](#use-aws). |
| A tool, download or API call in the agent gets `403` | The host is not in `policy/agent.yaml`. Add it, then call the reload API: [Allow a host](#allow-a-host). |
| `crane push` gets `403` | The namespace is not `raghav19`. Push to `ghcr.io/raghav19/<NAME>:<TAG>`. |
| A GitHub call gets `403` | The agent proxy allows a push to `raghav19/engineersdaybook` and a REST write on its issues and pull requests. It denies a merge, a file write, a removal and GraphQL. To change this, edit `policy/agent.yaml`, then call the reload API: [Allow a host](#allow-a-host). |
| Herdr opens its panes in `/home/agent`, not in the clone | Herdr restores the folders of its saved session. Close Herdr, run `rm ~/.config/herdr/session.json` in the sandbox, then open Herdr again. |
| `docker compose -p sandbox ps -a` shows the agent as `exited` | Read `docker logs sandbox-agent-1`. A limit can stop the container. Run `devcontainer up --workspace-folder .` again. The clone stays in the volume `sandbox-home`. |
| A tool fails with `network unreachable` | The tool ignores `HTTPS_PROXY`. Set the proxy of the tool to `http://10.200.0.2:18080`. |
| HTTPS calls in the agent fail with a certificate error | The agent proxy has a new CA, and the running agent still trusts the old one. [Restart the sandbox](#restart-the-sandbox). |
| The agent gets `Permission denied` | nono blocks a path outside the profile. See [The agent in nono](#the-agent-in-nono). |
| `nono: Sandbox initialization failed` with `overlaps` | A grant in `configs/nono-agent.json` holds a path that nono always denies. Grant a smaller folder. |
| mise says a config is not trusted | `MISE_PARANOID` needs a new trust after each edit of the file. Read the diff of the file, then run `mise trust <file>`. |

## Commands

| Command | What it does |
|---|---|
| `devcontainer up --workspace-folder .` | Starts the sandbox. On stopped containers, it starts them as they were. |
| `devcontainer exec --workspace-folder . <command>` | Runs your command in the agent sandbox. |
| `docker compose -p sandbox stop` | Stops the containers and deletes the token files. A close of the VS Code window does the same, and ends the agent sessions. `devcontainer up` starts them again, and `init.sh` gives the proxy a new CA and its tokens. |
| `docker compose -p sandbox down` | Deletes the token files, the containers and the networks. The volumes stay. Never add `-v`: it deletes the clone and the logins. |
| `docker volume rm sandbox-cache` | Clears the tool caches, after a `down`. The clone and the logins stay. |
| `docker compose -p sandbox down && devcontainer up --workspace-folder .` | Applies an edit of `compose.yaml`, `devcontainer.json` or a policy. See [Restart the sandbox](#restart-the-sandbox). |
| The reload call of [Allow a host](#allow-a-host) | Applies an edit under `transforms` in `policy/agent.yaml` at once, with no restart. |
| `docker compose -p sandbox ps` | Shows `(starting)`, `(healthy)` or `(unhealthy)`. |
| `docker logs -f sandbox-proxy-1` | Follows the audit log of the proxy: one JSON line for each request. |

## References

- Anthropic: [Beyond permission prompts: making Claude Code more secure and autonomous](https://www.anthropic.com/engineering/claude-code-sandboxing) (2025-10-20)
- Claude Code docs: [Sandboxing](https://code.claude.com/docs/en/sandboxing) and [Security](https://code.claude.com/docs/en/security)
- Simon Willison: [The lethal trifecta for AI agents](https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/) (2025-06-16)
- Simon Willison: [Agents Rule of Two and The Attacker Moves Second](https://simonwillison.net/2025/Nov/2/new-prompt-injection-papers/) (2025-11-02)
- Nasr, Carlini, Tramèr and others: [The Attacker Moves Second](https://arxiv.org/abs/2510.09023) (2025-10-10)
- OWASP: [Top 10 for Agentic Applications](https://genai.owasp.org/2025/12/09/owasp-top-10-for-agentic-applications-the-benchmark-for-agentic-security-in-the-age-of-autonomous-ai/) (2025-12-09)
- NIST: [AI Agent Standards Initiative](https://www.nist.gov/news-events/news/2026/02/announcing-ai-agent-standards-initiative-interoperable-and-secure) (2026-02-17)
- Vendor sandboxes: [Codex](https://developers.openai.com/codex/agent-approvals-security), [GitHub Copilot firewall](https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-firewall), [Gemini CLI](https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/sandbox.md) and [Docker Sandboxes](https://docs.docker.com/ai/sandboxes/security/)
- Claude Code [security advisories](https://github.com/anthropics/claude-code/security/advisories)
- Research note: [agent-sandbox-incidents](../docs/research/agent-sandbox-incidents.md)
