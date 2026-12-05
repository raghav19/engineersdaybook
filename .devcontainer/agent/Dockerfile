# syntax=docker/dockerfile:1
# The agent image of the sandbox. Build and push: ../README.md#update-the-agent-image

FROM debian:trixie-slim AS stage1-base
ARG MISE_INSTALLER_URL=https://mise.run

ENV MISE_DATA_DIR=/opt/mise \
    MISE_CACHE_DIR=/tmp/mise-cache \
    MISE_INSTALL_PATH=/usr/local/bin/mise \
    COMPLETIONS_DIR=/home/agent/.local/share/bash-completion/completions

# No podman: the agent builds with docker buildx through the builder and pushes with crane.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      curl ca-certificates git xz-utils bzip2 bash-completion tar gzip libstdc++6 procps less openssh-client nano \
 && rm -rf /var/lib/apt/lists/* \
 && ldconfig

RUN useradd --create-home --uid 1000 --shell /bin/bash agent \
 && mkdir -p /opt/mise /home/agent/.cache/terraform-providers \
 && chown -R agent:agent /opt/mise /home/agent

RUN curl -fsSL $MISE_INSTALLER_URL | sh
USER agent


FROM stage1-base AS stage2-runtimes
COPY agent/tools/runtimes.toml /etc/mise/conf.d/runtimes.toml
RUN mise install --yes && rm -rf /opt/mise/installs/node/*/include

FROM stage1-base AS stage4-infra
COPY agent/tools/infra.toml /etc/mise/conf.d/infra.toml
RUN mise install --yes

FROM stage1-base AS stage5-dev
COPY agent/tools/dev.toml /etc/mise/conf.d/dev.toml
RUN mise install --yes

FROM stage1-base AS stage6-agents
COPY agent/tools/agents.toml /etc/mise/conf.d/agents.toml
RUN mise install --yes

FROM stage1-base AS stage7-lsp
COPY agent/tools/lsp.toml /etc/mise/conf.d/lsp.toml
# Removes TypeScript. The JSON server, the only server Fresh uses, runs without it.
RUN mise install --yes \
 && rm -rf /opt/mise/installs/npm-vscode-langservers-extracted/*/node_modules/.mise/typescript@*

FROM stage1-base AS stage9-token-economizer
ARG TE_REPO=https://github.com/microsoft/TokenEconomizer.git
ARG TE_REF=747b8016538c13da7ba9d455b89e5e6595bf5294
RUN git clone $TE_REPO /home/agent/token-economizer \
 && git -C /home/agent/token-economizer checkout --detach $TE_REF \
 && rm -rf /home/agent/token-economizer/.git /home/agent/token-economizer/tests /home/agent/token-economizer/experiments /home/agent/token-economizer/docs /home/agent/token-economizer/.github /home/agent/token-economizer/README.md /home/agent/token-economizer/SECURITY.md /home/agent/token-economizer/CLAUDE.md /home/agent/token-economizer/.gitattributes /home/agent/token-economizer/.gitignore

# A stage of its own, so a tool bump does not fetch the plugins again.
FROM stage1-base AS stage8-plugins
COPY agent/tools/agents.toml /etc/mise/conf.d/agents.toml
COPY --from=stage6-agents /opt/mise/installs /opt/mise/installs
COPY --from=stage9-token-economizer /home/agent/token-economizer /opt/token-economizer
ENV PATH=/opt/mise/shims:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
RUN mise reshim

RUN herdr plugin install --yes --ref 7f2689bb0880c72fe7465a1dbd44519fb5cb4476 pseudovar/herdr-plugin-token-usage

# ADD fetches only the folder after the colon, without .git.
# The target is plugins/, languages/ or themes/, then packages/<name>.
ADD --chown=agent:agent https://github.com/sinelaw/fresh-plugins.git#3f327361b8b64e6e192386e5badda9d22241c854:todo-highlighter /home/agent/.config/fresh/plugins/packages/todo-highlighter
ADD --chown=agent:agent https://github.com/sinelaw/fresh-plugins.git#3f327361b8b64e6e192386e5badda9d22241c854:color-highlighter /home/agent/.config/fresh/plugins/packages/color-highlighter
ADD --chown=agent:agent https://github.com/sinelaw/fresh-plugins.git#3f327361b8b64e6e192386e5badda9d22241c854:themes/catppuccin /home/agent/.config/fresh/themes/packages/catppuccin
ADD --chown=agent:agent https://github.com/2fd/dotfiles-fresh-language.git#2b8c0e58721001dba0b7f9bf7608ee8b52e04261 /home/agent/.config/fresh/languages/packages/dotfiles-fresh-language

# Must equal CLAUDE_CONFIG_DIR in ../compose.yaml, so the paths in installed_plugins.json stay valid.
ENV CLAUDE_CONFIG_DIR=/home/agent/.claude
# Plugins go into a seed that stage10 copies as root. Docs: https://code.claude.com/docs/en/plugins/org.md#seed-containers-and-ci
# Each ref must equal its ref in ../configs/managed-settings.json, or `marketplace add` fails.
RUN export CLAUDE_CODE_PLUGIN_CACHE_DIR=/home/agent/claude-seed \
 && claude plugin marketplace add DietrichGebert/ponytail#16352ac229eb08a9598dcae48fe9f2b342567d86 && claude plugin install ponytail@ponytail \
 && claude plugin marketplace add ejklock/claude-mermaid-render#ece658fe3efbed4b91bc27fb6c37f85eca59b868 && claude plugin install mermaid-render@mermaid-render
# Keeps only ~/.claude/plugins. The rest of ~/.claude is agent state.
RUN claude plugin marketplace add /opt/token-economizer && claude plugin install tokeneconomizer@tokeneconomizer \
 && find "$CLAUDE_CONFIG_DIR" -mindepth 1 -maxdepth 1 ! -name plugins -exec rm -rf {} +

# The extensions of the workbench. The build has network, the workbench has none, so the image carries them.
# The list is customizations.vscode.extensions of ../devcontainer.json. The build installs the latest version of each id.
# ARG: the commit of the VS Code Server that installs them, and the hash of its archive.
# Bump the commit with the VS Code stable release. An extension needs a server at least as new as its engines.vscode.
FROM stage1-base AS stage11-vscode-extensions
ARG VSCODE_COMMIT=fd90a6deb021003d28f232fd2199a70348aa3d28
ARG VSCODE_SERVER_SHA256=9d53e72323b76a9212b6bc0fff4eb167a04312eac9889589c7546060b30bcebc
USER root
RUN mkdir -p /opt/vscode-extensions && chown agent:agent /opt/vscode-extensions
USER agent
RUN --mount=type=bind,source=agent/install-vscode-extensions.sh,target=/tmp/install.sh \
    --mount=type=bind,source=devcontainer.json,target=/tmp/devcontainer.json \
    bash /tmp/install.sh

FROM stage1-base AS stage10-final
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends binutils fonts-liberation \
 && rm -rf /var/lib/apt/lists/*
# Docker client and buildx only, no daemon. Steps: https://docs.docker.com/engine/install/debian/
RUN install -m 0755 -d /etc/apt/keyrings \
 && curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc \
 && echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian trixie stable" >/etc/apt/sources.list.d/docker.list \
 && apt-get update \
 && apt-get install -y --no-install-recommends docker-ce-cli=5:29.10.1-1~debian.13~trixie docker-buildx-plugin=0.39.1-1~debian.13~trixie \
 && rm -rf /var/lib/apt/lists/*
USER agent
COPY --from=stage2-runtimes --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage4-infra --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage5-dev --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage6-agents --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage7-lsp --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY agent/tools/ /etc/mise/conf.d/
RUN mise reshim

# The config links of ../lifecycle/on-create.sh replace a stage8 file at the same path.
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.config/fresh /home/agent/.config/fresh
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.config/herdr /home/agent/.config/herdr
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.local/state/herdr /home/agent/.local/state/herdr
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.claude /home/agent/.claude
# No --chown: the seed belongs to root. CLAUDE_CODE_PLUGIN_SEED_DIR in ../compose.yaml must equal this path.
COPY --from=stage8-plugins /home/agent/claude-seed /opt/claude-seed

# No --chown: TokenEconomizer belongs to root. The state of the plugin stays in ~/.tokeneconomizer.
COPY --from=stage9-token-economizer /home/agent/token-economizer /opt/token-economizer
RUN mkdir -p /home/agent/.tokeneconomizer /home/agent/.qwen

# The extensions of the workbench belong to root, so a planted extension cannot change them.
COPY --from=stage11-vscode-extensions --chown=root:root /opt/vscode-extensions /opt/vscode-extensions

# The shell setup and the completions are files of the image. Under gVisor, a process start costs 0.1 to 0.4 s, so 17 completion commands at each start were slow.
COPY --chown=agent:agent agent/bash_aliases /home/agent/.bash_aliases
RUN --mount=type=bind,source=agent/completions.sh,target=/tmp/completions.sh PATH=/opt/mise/shims:$PATH bash /tmp/completions.sh

USER root
# Keeps the plugins read-only for the agent.
RUN chmod -R go-w /opt/claude-seed /opt/token-economizer /opt/vscode-extensions
# Skeleton: the home is a volume at run time. ../lifecycle/on-create.sh copies it.
# Docker copies the empty clone folder into a new home volume.
# The first hook then finds the workspaceFolder of ../run/agent/devcontainer.json.
# The workbench service mounts two folders into its home volume. Docker copies the folders of this skeleton, with their owner, into a new volume.
# Without them, Docker makes the parent folders as root, and VS Code Server cannot write there.
# The link makes VS Code Server read its extensions from /opt/vscode-extensions.
RUN mkdir -p /usr/share/sandbox \
 && mv /home/agent /usr/share/sandbox/home \
 && mkdir -p /home/agent/engineersdaybook /home/agent/.herdr/worktrees /home/agent/.vscode-server /home/agent/.docker \
 && echo '{}' > /home/agent/.docker/config.json \
 && ln -s /opt/vscode-extensions /home/agent/.vscode-server/extensions \
 && chown -R agent:agent /home/agent

# Build-time env only. The run-time env and the command are in ../compose.yaml.
ENV PATH=/opt/mise/shims:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8
