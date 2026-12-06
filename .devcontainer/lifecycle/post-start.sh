#!/usr/bin/env bash
# The postStartCommand of ../agent-run.json. It runs after each start of the agent container.
# It cleans one marker, writes the shell init cache and writes the ready file. Shell setup and completions come from the mise.toml of the repo: its [env] and [hooks] postinstall.
set -euo pipefail

# Trap: the home volume keeps the mise "install not finished" markers.
# With a marker, mise installs the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# Reads the session files into the page cache, so `claude -r` starts warm.
# In the background, so the healthcheck does not wait.
nohup find "$HOME/.claude/projects" -name '*.jsonl' -exec cat {} + >/dev/null 2>&1 &

# Shell init cache: ~/.bashrc sources these files.
# Trap: under gVisor each program takes 0.1 to 1 s to start. Run each one here, not in each shell.
# The folder is a tmpfs (../compose.yaml), so each start makes the files again and a new image never reads old files.
# starship init bash prints a stub that starts starship again. --print-full-init prints the full script.
cache=$HOME/.cache/shell-init
mise activate bash --no-hook-env >"$cache/mise-activate.bash"
mise hook-env -s bash >"$cache/mise-hook-env.bash"
starship init bash --print-full-init >"$cache/starship.bash"
fzf --bash >"$cache/fzf.bash"

# The healthcheck in ../compose.yaml waits for this file.
# /tmp is a tmpfs, so each restart removes the file.
touch /tmp/sandbox-ready
