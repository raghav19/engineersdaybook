# ~/.bashrc of the agent. Debian ~/.bashrc sources it.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# Trap: under gVisor each program below takes 0.1 to 1 s to start. A shell that runs all of them takes seconds.
# _cached runs a command once, keeps its output in a file, and sources the file in each later shell.
# The folder is a tmpfs (../compose.yaml): the first shell of a container makes the files.
# A new container has an empty folder, so a new image never reads an old file.
_cache=$HOME/.cache/shell-init
_cached() {
    local file=$_cache/$1.bash
    shift
    if [[ ! -s $file ]]; then
        mkdir -p "$_cache"
        # mv is atomic: a second terminal never reads a half-written file.
        if "$@" > "$file.$$"; then mv "$file.$$" "$file"; else rm -f "$file.$$"; fi
    fi
    [[ ! -s $file ]] || source "$file"
}
_cached mise-activate mise activate bash --no-hook-env
_cached mise-hook-env mise hook-env -s bash
# --print-full-init: without it starship prints a stub that starts starship again.
_cached starship starship init bash --print-full-init
_cached fzf fzf --bash
# Completions live in ~/.local/share/bash-completion/completions, written by the
# [hooks] postinstall of each agent/tools/*.toml at image build time.
# bash-completion discovers them on the first Tab.
export BASH_COMPLETION_USER_DIR="$HOME/.local/share/bash-completion"
# Shell aliases (like k=kubectl) come from [shell_alias] in the agent/tools/*.toml files.
