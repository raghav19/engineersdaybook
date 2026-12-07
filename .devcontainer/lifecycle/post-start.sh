#!/usr/bin/env bash
# The postStartCommand of ../devcontainer.json. It runs after each container start.
set -euo pipefail

# Trap: the home volume keeps the mise "install not finished" markers.
# With a marker, mise installs the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# Loads Claude, nono and the sessions into memory, so starts are warm.
# In the background, so the healthcheck does not wait.
nohup find -H /opt/mise/installs/{claude,github-nolabs-ai-nono} "$HOME/.claude/projects" -type f \( -size +1M -o -name '*.jsonl' \) -exec cat {} + >/dev/null 2>&1 &

# Shell cache for ~/.bashrc. It also holds the [shell_alias] entries of ../agent/tools/*.toml.
# It puts the real tool folders before the shims in PATH. Without it, each shell starts mise twice.
cache=$HOME/.cache/shell-init
# The two writes overlap, because each one starts a program.
mise activate bash --no-hook-env >"$cache/mise-activate.bash" &
activate=$!
mise hook-env -s bash >"$cache/mise-hook-env.bash"
wait "$activate"

# Agent folders. nono grants only a folder that exists when it starts.
# prek-agent: keeps the agent out of your git hook programs.
mkdir -p /tmp/agent/cc-socks "$HOME/.cache/prek-agent" "$HOME/.cache/claude-cli-nodejs"

# The healthcheck in ../compose.yaml waits for this file.
# /tmp is a tmpfs, so each restart removes the file.
touch /tmp/sandbox-ready
