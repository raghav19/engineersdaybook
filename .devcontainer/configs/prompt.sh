# The prompt of the sandbox shell. It starts no process: starship started 3 processes at each prompt, about 0.2 s under gVisor.
# It shows the folder, the git branch and a cyan mark (✗ after an error). It does not show the git status, because that needs the git command.
PROMPT_DIRTRIM=2
__prompt_update() {
  local rc=$? g=$PWD h
  __prompt_mark=❯
  ((rc)) && __prompt_mark=✗
  __prompt_branch=
  # Find the .git of the repo. In a worktree, .git is a file that names the git folder.
  while [[ $g && ! -e $g/.git ]]; do g=${g%/*}; done
  [[ $g ]] || return 0
  if [[ -f $g/.git ]]; then
    read -r h <"$g/.git"
    h=${h#gitdir: }/HEAD
  else
    h=$g/.git/HEAD
  fi
  read -r h <"$h" 2>/dev/null || return 0
  if [[ $h == ref:* ]]; then __prompt_branch="${h#ref: refs/heads/} "; else __prompt_branch="${h:0:7} "; fi
}
PROMPT_COMMAND=__prompt_update
# Single quotes: bash expands the variables at each prompt, so a branch name is never run as a command.
PS1='\[\e[1;36m\]\w\[\e[0m\] \[\e[3;36m\]${__prompt_branch}\[\e[1;36m\]${__prompt_mark}\[\e[0m\] '
