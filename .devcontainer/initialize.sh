#!/usr/bin/env bash
# initializeCommand of devcontainer.json. It does the work that a container cannot do.
set -euo pipefail
cd "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}" # RAM. Only your user can open it.

# Only your user on this host can decrypt the Bitwarden access token.
systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - >sandbox-bws-token
chmod 0644 sandbox-bws-token # The service secrets has another uid.

# The public CAs of your k3d clusters, for the proxy.
k3d kubeconfig get --all | yq '.clusters[].cluster.certificate-authority-data | @base64d' >sandbox-kube-ca.crt

# A BuildKit upgrade needs a restart of its service.
installed=$(buildkitd --version | cut -d' ' -f2-)
if ! grep -qF "$installed" <<<"$(buildctl --addr "unix://$PWD/buildkit/buildkitd.sock" debug info)"; then
    echo "sandbox: BuildKit is stopped or old. Run: systemctl --user restart buildkit.service" >&2
    exit 1
fi
