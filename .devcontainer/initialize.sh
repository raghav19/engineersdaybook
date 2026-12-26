#!/usr/bin/env bash
# initializeCommand of devcontainer.json. It does the work that a container cannot do.
set -euo pipefail
cd "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}" # RAM. Only your user can open it.

# Only your user on this host can decrypt the Bitwarden access token.
systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - >sandbox-bws-token
chmod 0644 sandbox-bws-token # uid 10002 of the service secrets reads it.

# The public CAs of the local k3s and k3d clusters, for the proxy.
KUBECONFIG=~/.kube/config:/etc/rancher/k3s/k3s.yaml kubectl config view --raw -o json |
    jq -r '.clusters[]?.cluster | select(.server | test("//(127.0.0.1|0.0.0.0|localhost):"))
        | ."certificate-authority-data" // empty | @base64d' >sandbox-kube-ca.crt

# A BuildKit upgrade needs a restart of its service.
installed=$(buildkitd --version | cut -d' ' -f2-)
if ! grep -qF "$installed" <<<"$(buildctl --addr "unix://$PWD/buildkit/buildkitd.sock" debug info)"; then
    echo "sandbox: BuildKit is stopped or old. Run: systemctl --user restart buildkit.service" >&2
    exit 1
fi
