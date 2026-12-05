# ~/.bashrc of the agent. Debian ~/.bashrc sources it.
# The Dockerfile puts it in the home skeleton; on-create.sh copies it to the home volume.
# Trap: mise activate runs mise hook-env before each prompt, a process start of 0.1 to 0.4 s
# under gVisor. The --no-hook-env flag skips that; the next line runs it once instead.
eval "$(mise activate bash --no-hook-env)"
eval "$(mise hook-env -s bash)"
eval "$(starship init bash)"
eval "$(fzf --bash)"
# Completions live in ~/.local/share/bash-completion/completions, written by the
# [hooks] postinstall of each agent/tools/*.toml at image build time.
# bash-completion discovers them on the first Tab.
export BASH_COMPLETION_USER_DIR="$HOME/.local/share/bash-completion"
# Shell aliases (like k=kubectl) come from [shell_alias] in the agent/tools/*.toml files.
