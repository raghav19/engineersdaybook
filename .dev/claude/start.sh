#!/usr/bin/env bash
# Starts Claude in nono, in the same folder of the agent's clone. The alias `claude` runs it: setup.toml
set -euo pipefail
lib=$(dirname "$(dirname "$(realpath "$0")")")

# A worktree gives the name of its main clone.
repo=$(basename "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")")
cd "$HOME/agents/$repo/$(git rev-parse --show-prefix)"

# env -i: no variable of your shell reaches the agent, for example an AWS key.
# No exec: Herdr finds the agent by HERDR_AGENT in the environment of this script.
env -i HOME="$HOME" USER="$USER" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" TERM="${TERM:-}" COLORTERM="${COLORTERM:-}" LANG="${LANG:-}" \
    PATH="$HOME/agents/home/.local/share/mise/shims:/usr/bin" NONO_NO_UPDATE_CHECK=1 \
    "$lib/bin/nono" run -s --profile "$lib/agent/nono.json" --allow-cwd -- \
    /usr/lib/claude-code/claude --settings "$lib/claude/settings.json" "$@"
