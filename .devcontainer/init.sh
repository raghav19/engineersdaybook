#!/usr/bin/env bash
# Host-side initializeCommand of devcontainer.json. It starts the proxy on the host.
# Flow: docs/flows.md#start-flow
set -euo pipefail
cd "$(dirname "$0")"

fail() {
    echo "sandbox: $1. See .devcontainer/README.md#prerequisites" >&2
    exit 1
}

# The BuildKit folder of the host, for compose.yaml. Compose reads .env in this folder, which cannot expand $XDG_RUNTIME_DIR.
# The user runs a rootless buildkitd. README.md#build-images-in-the-sandbox. The file holds no secret.
sock=${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/buildkit/buildkitd.sock
[ -S "$sock" ] || fail "no BuildKit socket at $sock. Start a rootless buildkitd on the host"
# A buildkitd upgrade needs a restart of its service.
installed=$(buildkitd --version | cut -d' ' -f2-)
grep -qF "$installed" <<<"$(buildctl --addr "unix://$sock" debug info)" ||
    fail "buildkitd is not the installed version. Run: systemctl --user restart buildkit.service"
printf 'BUILDKIT_HOST_DIR=%s\n' "${sock%/*}" >.env

# The network of the sandbox. The proxy listens on its host address, so it must exist before the proxy starts.
# --internal: no route to the internet. 10.200.1.0/29 overlaps no host range: LAN, Docker, Podman (10.88-89), k3s (10.42-43).
# Must equal tunnel_listen in policy/agent.yaml, and the network and HTTPS_PROXY in compose.yaml.
docker network inspect sandbox0 >/dev/null 2>&1 ||
    docker network create --internal --subnet 10.200.1.0/29 --gateway 10.200.1.1 \
        --opt com.docker.network.bridge.name=sandbox0 sandbox0 >/dev/null

# The proxy gets the tokens itself. A start of a running proxy does nothing.
# --runtime: the link is in RAM, so the host keeps no unit file.
systemctl --user link --quiet --runtime "$PWD/sandbox-proxy.service"
systemctl --user reset-failed sandbox-proxy.service 2>/dev/null || true
systemctl --user start sandbox-proxy.service ||
    fail "the proxy did not start. Read: journalctl --user -u sandbox-proxy -n 20 -o cat"
