# ~/.bashrc of the agent. Debian ~/.bashrc sources it.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# Sources the shell cache. lifecycle/post-start.sh writes it.
# The cache exists only at run time.
# shellcheck shell=bash disable=SC1091
_cache=$HOME/.cache/shell-init
source "$_cache/mise-activate.bash"
source "$_cache/mise-hook-env.bash"
source "$_cache/starship.bash"
source "$_cache/fzf.bash"
# Completions live in ~/.local/share/bash-completion/completions, written by the
# [hooks] postinstall of each agent/tools/*.toml at image build time.
# bash-completion discovers them on the first Tab.
export BASH_COMPLETION_USER_DIR="$HOME/.local/share/bash-completion"
# Shell aliases (like k=kubectl) come from [shell_alias] in the agent/tools/*.toml files.
