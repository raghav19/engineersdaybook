#!/usr/bin/env bash
# The onCreateCommand of ../devcontainer.json. It runs once in each new agent container.
# Flow: ../docs/flows.md#start-flow
set -euo pipefail
# SANDBOX_WORKSPACE and REPO_URL come from ../compose.yaml.
ws=${SANDBOX_WORKSPACE:?SANDBOX_WORKSPACE is not set}

fail() {
    echo "on-create: $*" >&2
    exit 1
}

# Copies the home skeleton of the image into the home volume at each new container.
# The rest of the home stays: the clone, .claude, .qwen, .herdr and .cache.
# The old plugins go first, so only the plugins of this image stay.
rm -rf "$HOME/.claude/plugins"
# Trap: cp needs -f. The git pack files of the plugins have mode 0444.
cp -af /usr/share/sandbox/home/. "$HOME/" || fail "could not copy the home skeleton"
mkdir -p "$HOME/.claude" "$HOME/.qwen" "$HOME/.cache/terraform-providers" || fail "could not make the folders of the home"

# Without these files, VS Code applies the settings and extensions of devcontainer.json again.
# A change by hand in the remote settings is lost here.
rm -f "$HOME"/.vscode-server/data/Machine/{settings.json,.writeMachineSettingsMarker,.installExtensionsMarker}

# Clone once. /run/sandbox/source is read-only, so the agent pushes from its own clone.
# SANDBOX_BRANCH is optional. The default is the branch of the host checkout.
# Trap: the source can have a uid other than agent. Git then refuses it.
# git clone removes GIT_CONFIG_COUNT, so ../compose.yaml cannot set safe.directory here.
if [ ! -d "$ws/.git" ]; then
    git config --global safe.directory /run/sandbox/source || fail "could not trust /run/sandbox/source"
    git clone --no-hardlinks ${SANDBOX_BRANCH:+--branch "$SANDBOX_BRANCH"} /run/sandbox/source "$ws" || fail "git clone failed (branch: ${SANDBOX_BRANCH:-the default})"
    git -C "$ws" remote set-url origin "$REPO_URL" || fail "could not set origin to $REPO_URL"
fi

# The home volume keeps the Herdr session, so a new container restores the panes.
mkdir -p "$HOME/.config/herdr" "$HOME/.herdr/session-snapshots"
ln -sfn "$HOME/.herdr/session.json" "$HOME/.config/herdr/session.json"
ln -sfn "$HOME/.herdr/session-snapshots" "$HOME/.config/herdr/session-snapshots"

# Links into the read-only ../configs. A tool cannot write through a link.
c=/run/sandbox/configs
mkdir -p "$HOME/.config/k9s/skins" || fail "could not make the config folders"
ln -sfn "$c/herdr-config.toml" "$HOME/.config/herdr/config.toml"
ln -sfn "$c/k9s-skin-catppuccin-mocha.yaml" "$HOME/.config/k9s/skins/catppuccin-mocha.yaml"
ln -sfn "$c/k9s-skin-tokyo-night.yaml" "$HOME/.config/k9s/skins/tokyo-night.yaml"

# The docker config holds the ghcr.io login placeholder for crane. Keys: https://docs.docker.com/reference/cli/docker/#docker-cli-configuration-file-configjson-properties
# DOCKER_CONFIG and BUILDX_BUILDER come from ../compose.yaml. The home volume keeps the folder after a restart.
dc=${DOCKER_CONFIG:?DOCKER_CONFIG is not set}
mkdir -p "$dc" || fail "could not make $dc"
cp "$c/docker-config.json" "$dc/config.json" || fail "could not write $dc/config.json"
# The builder. buildx keeps it in $dc/buildx, and create refuses a name that exists.
# The endpoint must equal the --addr of the builder in ../compose.yaml, under the mount of the agent.
docker buildx inspect "$BUILDX_BUILDER" >/dev/null 2>&1 ||
    docker buildx create --name "$BUILDX_BUILDER" --driver remote unix:///run/buildkit/buildkitd.sock >/dev/null ||
    fail "could not define the builder $BUILDX_BUILDER"
