#!/usr/bin/env bash
# The postStartCommand of ../devcontainer.json: it runs after each start of the agent container, as the user agent. ../compose.yaml mounts it read-only.
# It writes the shell setup and the bash completions into the home volume, then the ready file for the healthcheck in ../compose.yaml.
set -euo pipefail

# Deletes the "install not finished" marker files of mise. The home volume keeps them between starts.
# With a marker, mise thinks the tool is not installed, so it tries to install the tool again. That fails: /opt/mise is read-only.
rm -rf "$HOME/.local/state/mise/incomplete-installs"

# The init scripts of mise, starship and fzf, written once here. Each new pane then reads files and starts no process.
# `mise activate` would run `mise hook-env` before each prompt, and `eval "$(starship init bash)"` starts starship twice at each pane start. A process start is slow under gVisor.
# The tool folders in /opt/mise are read-only and pinned, so a static PATH is safe. mise runs in /, so it reads no mise.toml of the repo. In a Herdr worktree, `mise hook-env` read the repo mise.toml: it took about 3 s at each prompt and put the wrong tools in PATH.
INIT_DIR="$HOME/.cache/shell-init"
mkdir -p "$INIT_DIR"
echo "export PATH=\"$(cd / && mise bin-paths | paste -sd:):\$PATH\"" >"$INIT_DIR/mise.sh"
starship init bash --print-full-init >"$INIT_DIR/starship.sh"
fzf --bash >"$INIT_DIR/fzf.sh"

# The shell setup. ~/.bashrc of Debian loads ~/.bash_aliases. The script writes the file again at each start, so the lines never add up.
# The alias k is kubectl with completion. The alias tu is the launcher of the token usage plugin of Herdr. Herdr writes it at each start.
cat >"$HOME/.bash_aliases" <<EOF
. $INIT_DIR/mise.sh
. $INIT_DIR/starship.sh
. $INIT_DIR/fzf.sh
alias k=kubectl
. "\$COMPLETIONS_DIR/kubectl" && complete -F __start_kubectl k
alias tu=~/.local/state/herdr/plugins/pseudovar.token-usage/bin/tu
EOF

# The bash completions of the tools in ../agent/tools/*.toml. Add one line for each new tool that has a completion.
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

# Reads the session files into the page cache, so `claude -r` starts from a warm cache. The job runs in the background, so the healthcheck does not wait for it.
nohup find "$HOME/.claude/projects" -name '*.jsonl' -exec cat {} + >/dev/null 2>&1 &

# The healthcheck in ../compose.yaml waits for this file. /tmp is a tmpfs, so a restart empties it.
touch /tmp/sandbox-ready
