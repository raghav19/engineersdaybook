#!/usr/bin/env bash
# The postStartCommand of ../devcontainer.json. It runs after each start of the agent container.
# It cleans one marker, writes the shell cache, makes the nono folder and writes the ready file.
set -euo pipefail

# Trap: the home volume keeps the mise "install not finished" markers.
# With a marker, mise installs the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# Reads the session files into the page cache, so `claude -r` starts warm.
# In the background, so the healthcheck does not wait.
nohup find "$HOME/.claude/projects" -name '*.jsonl' -exec cat {} + >/dev/null 2>&1 &

# Shell cache for ~/.bashrc. It also holds the [shell_alias] entries of ../agent/tools/*.toml.
# It puts the real tool folders before the shims in PATH. Without it, each shell starts mise twice.
cache=$HOME/.cache/shell-init
# The two writes overlap, because each one starts a program.
mise activate bash --no-hook-env >"$cache/mise-activate.bash" &
activate=$!
mise hook-env -s bash >"$cache/mise-hook-env.bash"
wait "$activate"

# Agent folders. nono grants only a folder that exists when it starts.
# prek-agent: the agent has its own hooks cache, so it cannot change the hooks that you run.
mkdir -p /tmp/agent/cc-socks "$HOME/.cache/prek-agent" "$HOME/.cache/claude-cli-nodejs"

# The healthcheck in ../compose.yaml waits for this file.
# /tmp is a tmpfs, so each restart removes the file.
touch /tmp/sandbox-ready
