#!/usr/bin/env bash
# initializeCommand of devcontainer.json. It does the work that a container cannot do.
set -euo pipefail
cd "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}" # RAM. Only your user can open it.

# Only your user on this host can decrypt the Bitwarden access token.
systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - >sandbox-bws-token
chmod 0644 sandbox-bws-token # The service secrets has another uid.

# The CA and an admin token of the optional k3d cluster (k3d.yaml). Without the cluster, both files are empty.
{
    kubectl config view --raw -o jsonpath='{.clusters[?(@.name=="k3d-sandbox")].cluster.certificate-authority-data}' |
        base64 -d >sandbox-kube-ca.crt
    kubectl --context k3d-sandbox -n kube-system create token sandbox-admin --duration=720h >sandbox-kube-token
} || echo "sandbox: no k3d cluster, so kubectl does not work. See .devcontainer/k3d.yaml" >&2
chmod 0644 sandbox-kube-token # The proxy has another uid.
