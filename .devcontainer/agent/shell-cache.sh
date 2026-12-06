#!/usr/bin/env bash
# Image build step: writes the shell init cache that agent/.bashrc sources.
# Usage: shell-cache.sh <output folder>
# Why: under gVisor a large program takes 0.1 to 1 s to start. This script runs each program once at build time.
# A shell then sources plain files. Flow: ../AGENTS.md, section "Shell init cache".
set -euo pipefail

out=${1:?usage: shell-cache.sh <output folder>}
framework=/usr/share/bash-completion/bash_completion
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
    echo "shell-cache: $*" >&2
    exit 1
}
[ -r "$framework" ] || fail "no $framework"

# The four programs. starship prints a stub without --print-full-init, and the stub starts starship again.
# Trap: mise activate writes the PATH of this build into two lines. Remove them. A shell must use its own PATH.
# mise activate puts the shims folder in front of PATH, and mise hook-env puts the install folders in front of that.
# mise-path.bash does both, with the names of the folders from this build.
raw=$(mise activate bash --no-hook-env)
shims=${MISE_DATA_DIR:?MISE_DATA_DIR is not set}/shims
case $raw in *"export PATH='$shims:"*) ;; *) fail "mise activate does not put $shims first" ;; esac
grep -v -e "^export __MISE_ORIG_PATH=" -e "^export PATH=" <<< "$raw" > "$work/mise-activate.bash"
first=$(mise bin-paths | head -n 1)
[ -n "$first" ] || fail "mise bin-paths printed nothing"
{
    printf 'case ":$PATH:" in *":%s:"*) ;; *) PATH="%s:$PATH" ;; esac\n' "$shims" "$shims"
    printf 'case ":$PATH:" in *":%s:"*) ;; *) PATH="%s:$PATH" ;; esac\n' "$first" "$(mise bin-paths | paste -sd:)"
    echo 'export PATH'
} > "$work/mise-path.bash"
starship init bash --print-full-init > "$work/starship.bash"
fzf --bash > "$work/fzf-all.bash"

# fzf --bash is two scripts. The key bindings are cheap. The completion part starts about eight processes.
marker=$(grep -n '^### completion.bash ###' "$work/fzf-all.bash" | cut -d: -f1)
[ -n "$marker" ] || fail "fzf --bash has no completion.bash marker"
head -n "$((marker - 1))" "$work/fzf-all.bash" > "$work/fzf-keys.bash"
tail -n "+$marker" "$work/fzf-all.bash" > "$work/fzf-completion-original.bash"

# Flatten: source a script once, record what it created, and write that as plain definitions.
# snap writes the names of the functions and variables, the complete entries and the shopt settings.
cat > "$work/snap.sh" <<'EOF'
snap() {
    declare -F | awk '{print $3}' | sort > "$1.f"
    declare -p | sed 's/^declare [^ ]* //; s/=.*//' | sort > "$1.v"
    complete -p | sort > "$1.c"
    shopt -p | sort > "$1.s"
}
# The shopt lines come first: the function bodies need extglob when bash reads them.
emit() {
    comm -13 "$1.s" "$2.s"
    for f in $(comm -13 "$1.f" "$2.f"); do declare -f "$f"; done
    for v in $(comm -13 "$1.v" "$2.v"); do declare -p "$v" 2> /dev/null; done
    comm -13 "$1.c" "$2.c"
}
EOF

# Child shells are interactive: the scripts test for it. The warnings about the terminal are not errors.
run_interactive() {
    bash --norc --noprofile -i -c "$1" 2> "$work/stderr" || { cat "$work/stderr" >&2; fail "child shell failed"; }
}

# Reference run: the original scripts in the order of .bashrc.
run_interactive "
source $work/snap.sh
snap $work/s0
source $framework
snap $work/s1
source $work/mise-activate.bash; source $work/mise-path.bash; source $work/starship.bash
source $work/fzf-keys.bash
snap $work/s2
source $work/fzf-completion-original.bash
snap $work/ref
emit $work/s0 $work/s1 > $work/bash-completion.bash
emit $work/s2 $work/ref > $work/fzf-completion.bash
"

# Check: a fresh shell that sources the flat files must equal the reference run.
run_interactive "
source $work/snap.sh
source $work/bash-completion.bash
source $work/mise-activate.bash; source $work/mise-path.bash; source $work/starship.bash
source $work/fzf-keys.bash
source $work/fzf-completion.bash
snap $work/flat
"
for kind in f v c s; do
    diff "$work/ref.$kind" "$work/flat.$kind" > /dev/null || fail "the flat files differ from the original scripts (kind $kind)"
done

# Check: each file exists, has content, and parses. The full starship script is far larger than its stub.
for f in mise-activate mise-path starship fzf-keys bash-completion fzf-completion; do
    [ -s "$work/$f.bash" ] || fail "$f.bash is empty"
    # -O extglob: bash -n does not run the shopt line at the top of the file.
    bash -O extglob -n "$work/$f.bash" || fail "$f.bash does not parse"
done
[ "$(wc -c < "$work/starship.bash")" -gt 1000 ] || fail "starship.bash is only a stub"
! grep -q 'print-full-init' "$work/starship.bash" || fail "starship.bash still starts starship"
! grep -q "^export PATH=" "$work/mise-activate.bash" || fail "mise-activate.bash has a fixed PATH"

mkdir -p "$out"
for f in mise-activate mise-path starship fzf-keys bash-completion fzf-completion; do
    cp "$work/$f.bash" "$out/$f.bash"
done
echo "shell-cache: wrote $(ls "$out" | wc -l) files to $out"
