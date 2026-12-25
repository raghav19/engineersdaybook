# syntax=docker/dockerfile:1
# The agent image of the sandbox. Build and push: ../README.md#update-the-agent-image

FROM debian:trixie-slim AS stage1-base
ARG MISE_INSTALLER_URL=https://mise.run

ENV MISE_DATA_DIR=/opt/mise \
    MISE_CACHE_DIR=/tmp/mise-cache \
    MISE_INSTALL_PATH=/opt/mise/bin/mise \
    PATH=/opt/mise/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# The image has no Docker daemon. infra.toml adds the Docker CLI and buildx for the host BuildKit of ../compose.yaml.
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      curl ca-certificates git xz-utils bzip2 bash-completion tar gzip libstdc++6 procps less openssh-client nano \
 && rm -rf /var/lib/apt/lists/* \
 && ldconfig

RUN useradd --create-home --uid 1000 --shell /bin/bash agent \
 && mkdir -p /opt/mise /home/agent/.cache/terraform-providers /home/agent/.cache/tflint-plugins \
 && chown -R agent:agent /opt/mise /home/agent

RUN curl -fsSL $MISE_INSTALLER_URL | sh
USER agent


FROM stage1-base AS stage2-runtimes
COPY agent/tools/runtimes.toml /etc/mise/conf.d/runtimes.toml
# A new week runs mise install again, so "2.1" gets the newest 2.1.x.
# Must equal the --build-arg in publish-sandbox-image.yaml.
ARG TOOLS_WEEK
# nono command rules refuse to run a program that the group can write.
RUN mise install --yes && rm -rf /opt/mise/installs/node/*/include \
 && chmod -R g-w /opt/mise/installs/python

FROM stage1-base AS stage4-infra
COPY agent/tools/infra.toml /etc/mise/conf.d/infra.toml
# The weekly refresh: see stage2-runtimes.
ARG TOOLS_WEEK
RUN mise install --yes

FROM stage1-base AS stage5-dev
COPY agent/tools/dev.toml /etc/mise/conf.d/dev.toml
# The weekly refresh: see stage2-runtimes.
ARG TOOLS_WEEK
RUN mise install --yes

FROM stage1-base AS stage6-agents
COPY agent/tools/agents.toml /etc/mise/conf.d/agents.toml
# The weekly refresh: see stage2-runtimes.
ARG TOOLS_WEEK
RUN mise install --yes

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
ENV PATH=/opt/mise/shims:/opt/mise/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
RUN mise reshim

RUN herdr plugin install --yes --ref 7f2689bb0880c72fe7465a1dbd44519fb5cb4476 pseudovar/herdr-plugin-token-usage

# Must equal CLAUDE_CONFIG_DIR in ../compose.yaml, so the paths in installed_plugins.json stay valid.
ENV CLAUDE_CONFIG_DIR=/home/agent/.claude
# Plugins go into a seed that stage10 copies as root. Docs: https://code.claude.com/docs/en/plugins/org.md#seed-containers-and-ci
# Each ref here is the only pin. ../configs/managed-settings.json names the marketplace folder of the seed.
RUN export CLAUDE_CODE_PLUGIN_CACHE_DIR=/home/agent/claude-seed \
 && claude plugin marketplace add DietrichGebert/ponytail#16352ac229eb08a9598dcae48fe9f2b342567d86 && claude plugin install ponytail@ponytail \
 && claude plugin marketplace add ejklock/claude-mermaid-render#ece658fe3efbed4b91bc27fb6c37f85eca59b868 && claude plugin install mermaid-render@mermaid-render
# Keeps only ~/.claude/plugins. The rest of ~/.claude is agent state.
RUN claude plugin marketplace add /opt/token-economizer && claude plugin install tokeneconomizer@tokeneconomizer \
 && find "$CLAUDE_CONFIG_DIR" -mindepth 1 -maxdepth 1 ! -name plugins -exec rm -rf {} +

FROM stage1-base AS stage10-final
USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends binutils fonts-liberation \
 && rm -rf /var/lib/apt/lists/*
USER agent
COPY --from=stage2-runtimes --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage4-infra --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage5-dev --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY --from=stage6-agents --chown=agent:agent /opt/mise/installs /opt/mise/installs
COPY agent/tools/ /etc/mise/conf.d/
RUN mise reshim
# Triggers the [hooks] postinstall of each tools/*.toml. They write bash completions to
# ~/.local/share/bash-completion/completions, the default user folder of bash-completion.
RUN mise install --yes

# HERDR_CONFIG_PATH in ../compose.yaml replaces the config.toml of stage8.
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.config/herdr /home/agent/.config/herdr
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.local/state/herdr /home/agent/.local/state/herdr
COPY --from=stage8-plugins --chown=agent:agent /home/agent/.claude /home/agent/.claude
# Opens TTT in the active worktree. Here, not in stage8: its build step finds the ttt of dev.toml on PATH, so it downloads no other ttt.
RUN PATH=/opt/mise/shims:$PATH herdr plugin install --yes --ref 4a4913fc58e85be304dc510e24e28e96231cd525 eugenioenko/ttt/herdr-plugin
# CLAUDE_CODE_PLUGIN_SEED_DIR in ../compose.yaml must equal this path.
COPY --from=stage8-plugins /home/agent/claude-seed /opt/claude-seed

# The state of TokenEconomizer stays in ~/.tokeneconomizer.
COPY --from=stage9-token-economizer /home/agent/token-economizer /opt/token-economizer
RUN mkdir -p /home/agent/.tokeneconomizer /home/agent/.qwen

# Shell setup: mise activation, prmt prompt, sk bindings, aliases, completions.
# on-create.sh copies the skeleton into the home volume.
COPY --chown=agent:agent agent/.bashrc /home/agent/.bashrc
# The language servers, formatters and grammars of TTT.
COPY --chown=agent:agent agent/ttt-settings.json /home/agent/.config/ttt/settings.json
# The Just grammar of the TTT plugin lang-just (MIT), with no plugin to approve.
ADD --chown=agent:agent --checksum=sha256:9c6ed82a9fef493c9cc7857f44c2b72128153dac9ec5f80f6a47c51056d42d44 \
    https://raw.githubusercontent.com/eugenioenko/ttt-plugins/ca7d59bb1f6dc9d706fcefc5167765837c31412b/lang-just/syntaxes/just.tmLanguage.json \
    /home/agent/.config/ttt/grammars/just.tmLanguage.json

USER root
# `read_only` in ../compose.yaml stops each change to the plugins at run time.
RUN chmod -R go-w /opt/claude-seed /opt/token-economizer
# docker build is a wrapper around buildx. Register the mise buildx as the docker plugin, so docker build finds it.
RUN mkdir -p /usr/local/lib/docker/cli-plugins \
 && ln -s "$(mise which docker-cli-plugin-docker-buildx)" /usr/local/lib/docker/cli-plugins/docker-buildx
# Skeleton: the home is a volume at run time. ../lifecycle/on-create.sh copies it.
# Docker copies the empty clone folder into a new home volume.
# The first hook then finds the workspaceFolder of ../devcontainer.json.
# The agent mounts its home as a volume. Docker copies the folders of this skeleton, with their owner, into a new volume.
# Without them, Docker makes the parent folders as root, and VS Code Server cannot write there.
RUN mkdir -p /usr/share/sandbox \
 && mv /home/agent /usr/share/sandbox/home \
 && mkdir -p /home/agent/engineersdaybook /home/agent/.herdr/worktrees /home/agent/.vscode-server /home/agent/.docker /home/agent/.cache \
 && echo '{}' > /home/agent/.docker/config.json \
 && chown -R agent:agent /home/agent

# Build-time env only. The run-time env and the command are in ../compose.yaml.
ENV PATH=/opt/mise/shims:/opt/mise/bin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8
