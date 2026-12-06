#!/usr/bin/env bash
# The postStartCommand of ../agent-run.json. It runs after each start of the agent container.
# It cleans one marker, writes the shell cache and writes the ready file.
set -euo pipefail
# shellcheck source=lib.sh
source "${BASH_SOURCE[0]%/*}/lib.sh"

# Trap: the home volume keeps the mise "install not finished" markers.
# With a marker, mise installs the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# Reads the session files into the page cache, so `claude -r` starts warm.
# In the background, so the healthcheck does not wait.
nohup find "$HOME/.claude/projects" -name '*.jsonl' -exec cat {} + >/dev/null 2>&1 &

# Shell cache for ~/.bashrc. A program start is slow under gVisor.
# --print-full-init: the default output is a stub that starts starship again.
# Trap: starship writes its own path into the cache. Run it through the shim, so the path is the real binary.
cache=$HOME/.cache/shell-init
# The four writes run at the same time: each one starts a program.
mise activate bash --no-hook-env >"$cache/mise-activate.bash" &
pids=($!)
mise hook-env -s bash >"$cache/mise-hook-env.bash" &
pids+=($!)
starship init bash --print-full-init >"$cache/starship.bash" &
pids+=($!)
real fzf --bash >"$cache/fzf.bash" &
pids+=($!)
for pid in "${pids[@]}"; do wait "$pid"; done

# The healthcheck in ../compose.yaml waits for this file.
# /tmp is a tmpfs, so each restart removes the file.
touch /tmp/sandbox-ready
