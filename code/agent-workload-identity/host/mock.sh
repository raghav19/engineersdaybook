#!/usr/bin/env bash
# The host install in a temp folder: the real SPIRE binaries, the same CA script and configs, throwaway keys.
# usage: mock.sh [<host>]
# Prints the output of spire-server agent list -output json. The default host is omarchy, as in spec.yaml.
set -euo pipefail
host=${1:-omarchy}
here=$(cd "$(dirname "$0")" && pwd)
version=1.16.0
archive=spire-$version-linux-amd64-musl.tar.gz
# From spire-1.16.0-linux-amd64-musl_sha256sum.txt of the release.
sha256=7bcf5e167151a1fc58293768462b44e155ba8784214582aefa6adf18c633d1d5
cache=$here/.cache
bin=$cache/spire-$version/bin

# Step 1: get the pinned SPIRE release once, and check its sha256.
if [ ! -x "$bin/spire-server" ]; then
    mkdir -p "$cache"
    curl -sSfL -o "$cache/$archive" "https://github.com/spiffe/spire/releases/download/v$version/$archive"
    echo "$sha256  $cache/$archive" | sha256sum --check --quiet
    tar -xzf "$cache/$archive" -C "$cache"
    rm "$cache/$archive"
fi

# Step 2: a temp folder in place of /etc/spire and /var/lib. Stop SPIRE and remove the folder at exit.
run=$(mktemp -d)
# nono lets the agent use Unix sockets only in PLUGIN_UNIX_SOCKET_DIR, and not in its subfolders.
sockets=${PLUGIN_UNIX_SOCKET_DIR:-$run}
server_sock=$sockets/$(basename "$run")-server.sock
agent_sock=$sockets/$(basename "$run")-agent.sock
pids=()
cleanup() {
    # Throwaway data: no graceful stop. After an error, spire-server does not exit on SIGTERM.
    {
        kill -KILL "${pids[@]}"
        wait
    } 2>/dev/null || true
    rm -rf "$run" "$server_sock" "$agent_sock"
}
trap cleanup EXIT
mkdir -p "$run/etc/server" "$run/etc/agent" "$run/lib/spire-server" "$run/lib/spire-agent"
for name in server agent; do
    sed -e "s#\"/etc/spire/#\"$run/etc/#" \
        -e "s#\"/var/lib/#\"$run/lib/#" \
        -e "s#\"/run/spire-server/api.sock\"#\"$server_sock\"#" \
        -e "s#\"/run/spire-agent/api.sock\"#\"$agent_sock\"#" \
        "$here/$name.conf" > "$run/$name.conf"
done

# Step 3: the node CA and the node certificate, as on the host.
"$here/make-node-ca.sh" "$run/ca" "$host" > /dev/null
cp "$run/ca/node-ca.crt" "$run/etc/server/"
cp "$run/ca/node.key" "$run/ca/node.crt" "$run/etc/agent/"

# Step 4: start the server, then export its bundle for the agent.
"$bin/spire-server" run -config "$run/server.conf" > "$run/server.log" 2>&1 &
pids+=($!)
for _ in $(seq 40); do
    "$bin/spire-server" healthcheck -socketPath "$server_sock" > /dev/null 2>&1 && break
    sleep 0.25
done
"$bin/spire-server" bundle show -format pem -socketPath "$server_sock" > "$run/etc/agent/bundle.pem"

# Step 5: start the agent. It is healthy after it attests.
"$bin/spire-agent" run -config "$run/agent.conf" > "$run/agent.log" 2>&1 &
pids+=($!)
for _ in $(seq 40); do
    "$bin/spire-agent" healthcheck -socketPath "$agent_sock" > /dev/null 2>&1 && break
    sleep 0.25
done

# Step 6: print the agent records.
"$bin/spire-server" agent list -output json -socketPath "$server_sock"
