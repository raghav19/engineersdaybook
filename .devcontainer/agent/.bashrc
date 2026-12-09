# ~/.bashrc of the agent.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# shellcheck shell=bash disable=SC1091
eval "$(mise activate bash)"
command -v code >/dev/null && export EDITOR='code --wait'
# Key bindings of sk, and completion of its flags.
# The image build writes the file.
source "$HOME/.local/share/skim/bindings.bash"
# sk draws inline below the prompt and erases its lines on exit.
# Full screen uses the alternate screen. If the terminal skips it, the list stays.
# 22 rows is the minimum height of the panel.
export SKIM_DEFAULT_OPTIONS="--height 40% --min-height 22"
# Prompt: directory, git branch, then ❯ (ok) or ✗ (last command failed).
# prmt starts once for each prompt.
# `short` shows the branch only: git status is slow on the volume.
PS1='$(prmt --shell bash --code $? "\n{path:cyan.bold}{git:cyan.italic:short: } {ok:cyan.bold:❯}{fail:cyan.bold:✗} ")'
# Reads the completions in ~/.local/share/bash-completion/completions, its default user folder.
# The [hooks] postinstall of each agent/tools/*.toml writes them at image build time.
# A login shell has it already, from /etc/profile.d.
[[ ${BASH_COMPLETION_VERSINFO-} ]] || source /usr/share/bash-completion/bash_completion
# Shell aliases (like k=kubectl) come from [shell_alias] in the agent/tools/*.toml files.
