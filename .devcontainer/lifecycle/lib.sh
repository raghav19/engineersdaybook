#!/usr/bin/env bash
# Shared by on-create.sh and post-start.sh. Source it, do not run it.

# Runs the real binary of a mise tool. A shim start costs 0.5 to 1 s under gVisor.
# With no match, it runs the shim.
real() {
    local tool=$1 bin
    shift
    for bin in /opt/mise/installs/"$tool"/*/.mise-bins/"$tool" /opt/mise/installs/"$tool"/*/"$tool"; do
        if [ -x "$bin" ]; then
            "$bin" "$@"
            return
        fi
    done
    "$tool" "$@"
}
