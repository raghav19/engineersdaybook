#!/usr/bin/env bash
# initializeCommand of devcontainer.json. It does the work that a container cannot do.
set -euo pipefail
K3D_DIR=$PWD/.devcontainer/k3d
cd "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}" # RAM. Only your user can open it.

# Only your user on this host can decrypt the Bitwarden access token.
systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token - >sandbox-bws-token
chmod 0644 sandbox-bws-token # The service secrets has another uid.

# The closed network of the k3d cluster.
# k3d needs the name of a gateway. No host address answers there.
docker network inspect k3d-sandbox >/dev/null 2>&1 ||
    docker network create --internal --subnet 172.30.0.0/24 --gateway 172.30.0.1 \
        -o com.docker.network.bridge.inhibit_ipv4=true k3d-sandbox >/dev/null

# The proxy mounts both files. They stay empty without a cluster.
: >sandbox-kube-ca.crt
: >sandbox-kube-token
# The cluster is optional: it needs k3d on the host.
# Trap: a k3d node is privileged, so on rootful Docker a cluster admin is root on the host.
if command -v k3d >/dev/null && grep -q name=rootless <<<"$(docker info -f '{{.SecurityOptions}}')"; then
    export K3D_DIR
    k3d cluster get sandbox >/dev/null 2>&1 || k3d cluster create --config "$K3D_DIR/cluster.yaml"
    k3d cluster start sandbox
    docker exec -i k3d-sandbox-server-0 kubectl apply -f - <"$K3D_DIR/admin.yaml"
    docker exec k3d-sandbox-server-0 kubectl -n kube-system create token sandbox-admin --duration=720h >sandbox-kube-token
    chmod 0644 sandbox-kube-token # The proxy has another uid.
    k3d kubeconfig get sandbox | yq '.clusters[].cluster.certificate-authority-data | @base64d' >sandbox-kube-ca.crt
else
    echo "sandbox: no k3d cluster. It needs k3d and rootless Docker." >&2
fi
