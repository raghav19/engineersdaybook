#!/usr/bin/env bash
# The postStartCommand of ../run/agent/devcontainer.json. It runs after each start of the agent container.
# It cleans one marker and writes the ready file. The image holds the shell setup and the completions: ../agent/bash_aliases and ../agent/completions.sh.
set -euo pipefail

# Trap: the home volume keeps the mise "install not finished" markers.
# With a marker, mise installs the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# Reads the session files into the page cache, so `claude -r` starts warm.
# In the background, so the healthcheck does not wait.
nohup find "$HOME/.claude/projects" -name '*.jsonl' -exec cat {} + >/dev/null 2>&1 &

# The healthcheck in ../compose.yaml waits for this file.
# /tmp is a tmpfs, so each restart removes the file.
touch /tmp/sandbox-ready
