#!/usr/bin/env bash
# The onCreateCommand of ../agent-run.json. It runs once in each new agent container.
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
mkdir -p "$HOME/.claude" "$HOME/.qwen" "$HOME/.herdr/worktrees" "$HOME/.cache/terraform-providers" || fail "could not make the folders of the home"

# Clone once. /run/sandbox/source is read-only, so the agent pushes from its own clone.
# SANDBOX_BRANCH is optional. The default is the branch of the host checkout.
# Trap: the source can have a uid other than agent. Git then refuses it.
# git clone removes GIT_CONFIG_COUNT, so ../compose.yaml cannot set safe.directory here.
if [ ! -d "$ws/.git" ]; then
    git config --global safe.directory /run/sandbox/source || fail "could not trust /run/sandbox/source"
    git clone --no-hardlinks ${SANDBOX_BRANCH:+--branch "$SANDBOX_BRANCH"} /run/sandbox/source "$ws" || fail "git clone failed (branch: ${SANDBOX_BRANCH:-the default})"
    git -C "$ws" remote set-url origin "$REPO_URL" || fail "could not set origin to $REPO_URL"
fi
(cd "$ws" && prek install --allow-missing-config) || fail "prek install failed"

# Shell init cache: generate once per container. The tmpfs in compose.yaml is empty at start.
# Sourcing a cached file is a bash builtin (~1 ms); spawning each tool is 0.3–1 s under gVisor.
mkdir -p "$HOME/.cache/shell-init" || fail "could not make shell init cache dir"
mise activate bash --no-hook-env > "$HOME/.cache/shell-init/mise-activate.bash" || fail "mise activate failed"
mise hook-env -s bash > "$HOME/.cache/shell-init/mise-hook-env.bash" || fail "mise hook-env failed"
bash -c 'eval "$(starship init bash)"; starship init bash --print-full-init' > "$HOME/.cache/shell-init/starship.bash" || fail "starship init failed"
fzf --bash > "$HOME/.cache/shell-init/fzf.bash" || fail "fzf init failed"

# The home volume keeps the Herdr session, so a new container restores the panes.
mkdir -p "$HOME/.config/herdr" "$HOME/.herdr/session-snapshots"
ln -sfn "$HOME/.herdr/session.json" "$HOME/.config/herdr/session.json"
ln -sfn "$HOME/.herdr/session-snapshots" "$HOME/.config/herdr/session-snapshots"

# Links into the read-only ../configs. A tool cannot write through a link.
c=/run/sandbox/configs
mkdir -p "$HOME/.config/fresh/themes" "$HOME/.config/k9s/skins" || fail "could not make the config folders"
ln -sfn "$c/fresh-config.json" "$HOME/.config/fresh/config.json"
ln -sfn "$c/omarchy-terminal.json" "$HOME/.config/fresh/themes/omarchy-terminal.json"
ln -sfn "$c/herdr-config.toml" "$HOME/.config/herdr/config.toml"
# ../configs/starship.toml must equal ~/.config/starship.toml on the host.
ln -sfn "$c/starship.toml" "$HOME/.config/starship.toml"
ln -sfn "$c/k9s-skin-catppuccin-mocha.yaml" "$HOME/.config/k9s/skins/catppuccin-mocha.yaml"
ln -sfn "$c/k9s-skin-tokyo-night.yaml" "$HOME/.config/k9s/skins/tokyo-night.yaml"

# The docker config holds the ghcr.io login placeholder and the builder proxy. Keys: https://docs.docker.com/reference/cli/docker/#docker-cli-configuration-file-configjson-properties
mkdir -p "$HOME/.docker" || fail "could not make ~/.docker"
# Remove first: the home volume may hold a stale symlink to the read-only configs mount.
# cp without rm would follow the symlink and get Permission denied.
rm -f "$HOME/.docker/config.json"
cp "$c/docker-config.json" "$HOME/.docker/config.json"
# buildx create refuses an existing name, and the home volume keeps the old builder.
rm -f "$HOME/.docker/buildx/instances/sandbox"
# The socket path must equal the buildkit-sock mount in ../compose.yaml.
docker buildx create --name sandbox --driver remote unix:///run/sandbox/buildkit/buildkitd.sock >/dev/null || fail "could not define the builder"
