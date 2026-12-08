# ~/.bashrc of the agent. Debian ~/.bashrc sources it.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# Sources the mise cache. lifecycle/post-start.sh writes it.
# The cache exists only at run time.
# shellcheck shell=bash disable=SC1091
_cache=$HOME/.cache/shell-init
# The mise cache replaces PATH. Saves the old PATH for the `code` command.
IFS=: read -ra _dirs <<<"$PATH"
source "$_cache/mise-activate.bash"
source "$_cache/mise-hook-env.bash"
# VS Code adds this folder to the PATH of its terminals.
for _dir in "${_dirs[@]}"; do [[ $_dir == */remote-cli ]] && PATH+=:$_dir; done
unset _dirs _dir
# Only a VS Code terminal can reach `code`. Others keep EDITOR of ../compose.yaml.
[[ ${VSCODE_IPC_HOOK_CLI-} ]] && command -v code >/dev/null && export EDITOR='code --wait'
# Key bindings of sk, and completion of its flags.
# The image build writes the file.
source "$HOME/.local/share/skim/bindings.bash"
# sk draws inline below the prompt and erases its lines on exit, as fzf did.
# Full screen uses the alternate screen. If the terminal skips it, the list stays.
# 22 rows is the minimum panel height of the fzf bindings.
export SKIM_DEFAULT_OPTIONS="--height 40% --min-height 22"
# Prompt: directory, git branch, then ❯ (ok) or ✗ (last command failed).
# prmt starts once for each prompt.
# `short` shows the branch only: git status is slow on the volume.
PS1='$(prmt --shell bash --code $? "\n{path:cyan.bold}{git:cyan.italic:short: } {ok:cyan.bold:❯}{fail:cyan.bold:✗} ")'
# Completions live in ~/.local/share/bash-completion/completions, written by the
# [hooks] postinstall of each agent/tools/*.toml at image build time.
# bash-completion loads each file at the first Tab of its command.
export BASH_COMPLETION_USER_DIR="$HOME/.local/share/bash-completion"
# Loads bash-completion at the first Tab, so a new shell starts fast.
# _comp_complete_load completes the same Tab: it loads the file of the command.
_load_completion() {
    source /usr/share/bash-completion/bash_completion && _comp_complete_load "$@"
}
# A login shell has it already, from /etc/profile.d.
[[ ${BASH_COMPLETION_VERSINFO-} ]] || complete -D -F _load_completion
# Shell aliases (like k=kubectl) come from [shell_alias] in the agent/tools/*.toml files.
