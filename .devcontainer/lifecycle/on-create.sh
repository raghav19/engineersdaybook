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
# The rest of the home stays: the clone, .claude, .qwen, the Herdr session and .cache.
# The old plugins go first, so only the plugins of this image stay.
rm -rf "$HOME/.claude/plugins"
# Trap: cp needs -f. The git pack files of the plugins have mode 0444.
cp -af /usr/share/sandbox/home/. "$HOME/" || fail "could not copy the home skeleton"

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

# nono can allow only a folder that exists when the agent starts.
# So make each folder that the nono profile allows. The profile is the one list.
profile=/run/sandbox/configs/nono-agent.json

# Step 1: read the folders of the profile, one on each line.
folders=$(jq -r '.filesystem.allow[], .filesystem.unix_socket_dir_bind[]' "$profile")

# Step 2: make each folder.
# shortcut: each entry is a folder. A file entry needs its own line here.
while read -r dir; do
    # The profile has the text $HOME. Put the real home folder in its place.
    dir=${dir/\$HOME/$HOME}
    mkdir -p "$dir" || fail "could not make $dir"
done <<<"$folders"

# The config holds the ghcr.io placeholder that crane sends. The proxy swaps in the real token.
# DOCKER_CONFIG is in the home volume (../compose.yaml), so a restart keeps it and the buildx state.
dc=${DOCKER_CONFIG:?DOCKER_CONFIG is not set}
mkdir -p "$dc" || fail "could not make $dc"
cp /run/sandbox/configs/docker-config.json "$dc/config.json" || fail "could not write $dc/config.json"

# Create the buildx builder. BUILDKIT_HOST gives the socket (../compose.yaml).
# create fails if the builder exists, so inspect checks first.
if ! docker buildx inspect "$BUILDX_BUILDER" >/dev/null 2>&1; then
    docker buildx create --name "$BUILDX_BUILDER" --driver remote >/dev/null ||
        fail "could not create the builder $BUILDX_BUILDER"
fi
