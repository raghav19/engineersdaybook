#!/usr/bin/env bash
# initializeCommand of devcontainer.json. It does the work that a container cannot do.
set -euo pipefail
cd "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}" # RAM. Only your user can open it.

# Only your user on this host can decrypt the Bitwarden access token.
systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - >sandbox-bws-token
chmod 0644 sandbox-bws-token # The service secrets has another uid.

# The proxy mounts both files. `just cluster-up` fills them.
touch sandbox-kube-ca.crt sandbox-kube-token
chmod 0644 sandbox-kube-token # The proxy has another uid.
