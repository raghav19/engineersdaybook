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
COPY tools/runtimes.toml /etc/mise/conf.d/runtimes.toml
RUN mise install --yes && rm -rf /opt/mise/installs/node/*/include

FROM stage1-base AS stage4-infra
COPY tools/infra.toml /etc/mise/conf.d/infra.toml
RUN mise install --yes

FROM stage1-base AS stage5-dev
COPY tools/dev.toml /etc/mise/conf.d/dev.toml
RUN mise install --yes

FROM stage1-base AS stage6-agents
COPY tools/agents.toml /etc/mise/conf.d/agents.toml
RUN mise install --yes

FROM stage1-base AS stage7-lsp
COPY tools/lsp.toml /etc/mise/conf.d/lsp.toml
# Removes TypeScript from vscode-langservers-extracted. The JSON server, the only one that Fresh uses, runs without it.
RUN mise install --yes \
 && rm -rf /opt/mise/installs/npm-vscode-langservers-extracted/*/node_modules/.mise/typescript@*

FROM stage1-base AS stage9-token-economizer
ARG TE_REPO=https://github.com/microsoft/TokenEconomizer.git
# TokenEconomizer 0.1.0: the newest commit of 2026-11-25.
ARG TE_REF=747b8016538c13da7ba9d455b89e5e6595bf5294
RUN git clone $TE_REPO /home/agent/token-economizer \
 && git -C /home/agent/token-economizer checkout --detach $TE_REF \
 && rm -rf /home/agent/token-economizer/.git /home/agent/token-economizer/tests /home/agent/token-economizer/experiments /home/agent/token-economizer/docs /home/agent/token-economizer/.github /home/agent/token-economizer/README.md /home/agent/token-economizer/SECURITY.md /home/agent/token-economizer/CLAUDE.md /home/agent/token-economizer/.gitattributes /home/agent/token-economizer/.gitignore

# Plugins at pinned versions. A stage of its own, so a bump of a tool does not fetch them again.
FROM stage1-base AS stage8-plugins
COPY tools/agents.toml /etc/mise/conf.d/agents.toml
COPY --from=stage6-agents /opt/mise/installs /opt/mise/installs
COPY --from=stage9-token-economizer /home/agent/token-economizer /opt/token-economizer
ENV PATH=/opt/mise/shims:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
RUN mise reshim

# The token usage plugin of Herdr: a commit after v0.5.0.
RUN herdr plugin install --yes --ref 7f2689bb0880c72fe7465a1dbd44519fb5cb4476 pseudovar/herdr-plugin-token-usage

# The review pane plugin of Herdr: v0.52.2. Send in v0.9.0 calls `herdr agent send`, which herdr 0.9.5 does not have.
RUN herdr plugin install --yes --ref bb71050caa5d3a0b1a414527783eb7a772447f9f persiyanov/herdr-reviewr

# Fresh packages. ADD fetches only the folder after the colon, without .git.
# The target folder depends on the kind: plugins/, languages/ or themes/, then packages/<name>.
# fresh-plugins: todo-highlighter 1.0.0, color-highlighter 1.0.0, catppuccin 1.0.0.
ADD --chown=agent:agent https://github.com/sinelaw/fresh-plugins.git#3f327361b8b64e6e192386e5badda9d22241c854:todo-highlighter /home/agent/.config/fresh/plugins/packages/todo-highlighter
ADD --chown=agent:agent https://github.com/sinelaw/fresh-plugins.git#3f327361b8b64e6e192386e5badda9d22241c854:color-highlighter /home/agent/.config/fresh/plugins/packages/color-highlighter
ADD --chown=agent:agent https://github.com/sinelaw/fresh-plugins.git#3f327361b8b64e6e192386e5badda9d22241c854:themes/catppuccin /home/agent/.config/fresh/themes/packages/catppuccin
# dotfiles-fresh-language 1.0.0.
ADD --chown=agent:agent https://github.com/2fd/dotfiles-fresh-language.git#2b8c0e58721001dba0b7f9bf7608ee8b52e04261 /home/agent/.config/fresh/languages/packages/dotfiles-fresh-language

# Claude Code plugins: ponytail v5.3.2, mermaid-render v0.4.0 and TokenEconomizer from stage9. Each one is pinned to a commit.
# Must equal CLAUDE_CONFIG_DIR in ../compose.yaml, so the paths in installed_plugins.json stay valid.
ENV CLAUDE_CONFIG_DIR=/home/agent/.claude
# Ponytail and Mermaid render go into a seed, which stage10 copies as root. Docs: https://code.claude.com/docs/en/plugins/org.md#seed-containers-and-ci
# Each ref must equal its ref in ../configs/managed-settings.json, or `marketplace add` fails.
RUN export CLAUDE_CODE_PLUGIN_CACHE_DIR=/home/agent/claude-seed \
 && claude plugin marketplace add DietrichGebert/ponytail#16352ac229eb08a9598dcae48fe9f2b342567d86 && claude plugin install ponytail@ponytail \
 && claude plugin marketplace add ejklock/claude-mermaid-render#ece658fe3efbed4b91bc27fb6c37f85eca59b868 && claude plugin install mermaid-render@mermaid-render
# Keeps only ~/.claude/plugins. managed-settings.json enables the plugins. The rest of ~/.claude is the state of the agent.
RUN claude plugin marketplace add /opt/token-economizer && claude plugin install tokeneconomizer@tokeneconomizer \
 && find "$CLAUDE_CONFIG_DIR" -mindepth 1 -maxdepth 1 ! -name plugins -exec rm -rf {} +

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
COPY tools/ /etc/mise/conf.d/
RUN mise reshim

# The plugins from stage8. The config links of ../lifecycle/on-create.sh replace a file from stage8 that has the same path.
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.config/fresh /home/agent/.config/fresh
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.config/herdr /home/agent/.config/herdr
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.local/state/herdr /home/agent/.local/state/herdr
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.claude /home/agent/.claude
# No --chown: the seed belongs to root. CLAUDE_CODE_PLUGIN_SEED_DIR in ../compose.yaml must equal this path.
COPY --from=stage8-plugins /home/agent/claude-seed /opt/claude-seed

# No --chown: TokenEconomizer belongs to root. The state of the plugin stays in ~/.tokeneconomizer.
COPY --from=stage9-token-economizer /home/agent/token-economizer /opt/token-economizer
RUN mkdir -p /home/agent/.tokeneconomizer /home/agent/.qwen

USER root
# Keeps the plugins read-only for the agent.
RUN chmod -R go-w /opt/claude-seed /opt/token-economizer
# The home is a volume at run time, so the image keeps its home files as a skeleton. ../lifecycle/on-create.sh copies them into the volume.
# The empty clone folder: Docker copies it into a new home volume, so the workspace folder of ../devcontainer.json exists before the first hook.
RUN mkdir -p /usr/share/sandbox \
 && mv /home/agent /usr/share/sandbox/home \
 && mkdir -p /home/agent/engineersdaybook \
 && chown -R agent:agent /home/agent

# Build-time env only. The run-time env and the command are in ../compose.yaml.
ENV PATH=/opt/mise/shims:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8
