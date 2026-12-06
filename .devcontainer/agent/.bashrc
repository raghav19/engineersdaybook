# ~/.bashrc of the agent. Debian ~/.bashrc sources it.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# Shell init: source the files that agent/shell-cache.sh wrote at image build time.
# Trap: under gVisor a large program takes 0.1 to 1 s to start. A command substitution here costs that for each program.
# The cache is in the image, so a new image brings a new cache. Do not copy it to the home volume.
_cache=/usr/share/sandbox/home/.cache/shell-init
source "$_cache/mise-activate.bash"
source "$_cache/mise-path.bash"
# Completions live in ~/.local/share/bash-completion/completions, written by the
# [hooks] postinstall of each agent/tools/*.toml at image build time.
# bash-completion finds them on the first Tab. Set the folder before the next block.
export BASH_COMPLETION_USER_DIR="$HOME/.local/share/bash-completion"
if [[ $- == *i* ]]; then
    # The Dockerfile removes /etc/profile.d/bash_completion.sh, so login and other shells load the framework here.
    source "$_cache/bash-completion.bash"
    source "$_cache/starship.bash"
    source "$_cache/fzf-keys.bash"
    source "$_cache/fzf-completion.bash"
fi
unset _cache
# Shell aliases (like k=kubectl) come from [shell_alias] in the agent/tools/*.toml files.
