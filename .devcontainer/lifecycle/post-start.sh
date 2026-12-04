#!/usr/bin/env bash
# The postStartCommand of ../devcontainer.json. It runs after each start of the agent container.
# It writes the shell setup, the completions and the ready file.
set -euo pipefail

# Trap: the home volume keeps the mise "install not finished" markers.
# With a marker, mise installs the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# Debian ~/.bashrc loads ~/.bash_aliases. Each start writes the file again, so lines never add up.
# tu runs the Herdr token usage plugin. Herdr writes that script at each start.
# Trap: `mise activate` runs `mise hook-env` before each prompt, a process start of 0.1 to 0.4 s under gVisor. Run it once here instead. The sandbox ignores the mise.toml files, so the PATH never changes.
cat >"$HOME/.bash_aliases" <<'EOF'
eval "$(mise activate bash --no-hook-env)"
eval "$(mise hook-env -s bash)"
eval "$(starship init bash)"
eval "$(fzf --bash)"
alias k=kubectl
. "$COMPLETIONS_DIR/kubectl" && complete -F __start_kubectl k
alias tu=~/.local/state/herdr/plugins/pseudovar.token-usage/bin/tu
EOF

# One line for each tool in ../agent/tools/*.toml that has a completion. See ../AGENTS.md.
mkdir -p "$COMPLETIONS_DIR"
kubectl completion bash >"$COMPLETIONS_DIR/kubectl"
helm completion bash >"$COMPLETIONS_DIR/helm"
kustomize completion bash >"$COMPLETIONS_DIR/kustomize"
k9s completion bash >"$COMPLETIONS_DIR/k9s"
fd --gen-completions bash >"$COMPLETIONS_DIR/fd"
flux completion bash >"$COMPLETIONS_DIR/flux"
just --completions bash >"$COMPLETIONS_DIR/just"
yq shell-completion bash >"$COMPLETIONS_DIR/yq"
herdr completion bash >"$COMPLETIONS_DIR/herdr"
docker completion bash >"$COMPLETIONS_DIR/docker"
crane completion bash >"$COMPLETIONS_DIR/crane"
uv generate-shell-completion bash >"$COMPLETIONS_DIR/uv"
gitleaks completion bash >"$COMPLETIONS_DIR/gitleaks"
starship completions bash >"$COMPLETIONS_DIR/starship"
rg --generate complete-bash >"$COMPLETIONS_DIR/rg"
echo complete -C terraform terraform >"$COMPLETIONS_DIR/terraform"
echo complete -C terragrunt terragrunt >"$COMPLETIONS_DIR/terragrunt"

# Reads the session files into the page cache, so `claude -r` starts warm.
# In the background, so the healthcheck does not wait.
nohup find "$HOME/.claude/projects" -name '*.jsonl' -exec cat {} + >/dev/null 2>&1 &

# The healthcheck in ../compose.yaml waits for this file.
# /tmp is a tmpfs, so each restart removes the file.
touch /tmp/sandbox-ready
