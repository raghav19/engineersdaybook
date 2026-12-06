# ~/.bashrc of the agent. Debian ~/.bashrc sources it.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# Shell init: lifecycle/post-start.sh writes these files to a tmpfs at each start.
# Trap: under gVisor each program takes 0.1 to 1 s to start. Do not run mise, starship or fzf here.
# The files exist only at run time, so shellcheck cannot follow them.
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
