#!/usr/bin/env bash
# Host-side initializeCommand of devcontainer.json. It writes the CA and the tokens.
# Flow: docs/flows.md#start-flow
set -euo pipefail
cd "$(dirname "$0")"

credential="$HOME/.config/credstore.encrypted/bws-token"
# Must equal the secrets and CA mounts in compose.yaml.
secrets="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/sandbox-secrets"
# Must equal the uid of x-proxy in compose.yaml.
proxy_uid=10001
# Must equal the uid of secrets-cleanup in compose.yaml.
cleanup_uid=10002
# Must equal the k3s CA mount in compose.yaml.
k3s_ca="$XDG_RUNTIME_DIR/sandbox-k3s-ca"
# Mode 644: README step 1 of code/agent-ops sets K3S_KUBECONFIG_MODE.
k3s_kubeconfig=/etc/rancher/k3s/k3s.yaml

fail() {
    echo "sandbox: $1. See .devcontainer/README.md#prerequisites" >&2
    exit 1
}

# A running proxy has its CA and tokens. Only a new proxy needs them.
if [ -n "$(docker compose -p sandbox -f compose.yaml ps -q --status running proxy)" ]; then
    exit 0
fi

# age asks for your password. README.md#prerequisites
token=$(systemd-creds --user decrypt --name=bws-token "$credential" - | age -d) ||
    fail "cannot open the Bitwarden token. Run devcontainer up in a terminal (step: password)"

# The folder is in RAM, so a reboot empties it.
install -d -m 0700 "$secrets"
# The default ACL (d:) gives the proxy read access to each new file.
# An ACL adds one user without root. chown needs root.
setfacl -m "u:$proxy_uid:rx,d:u:$proxy_uid:r" "$secrets"
# Lets secrets-cleanup delete the files. It gets no read access to them.
setfacl -m "u:$cleanup_uid:rwx" "$secrets"

# A new CA for each new proxy. The agent trusts only ca.crt.
# Trap: a running agent can keep the old ca.crt. Stop the whole sandbox.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
    -subj '/CN=sandbox egress proxy CA' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -keyout "$secrets/ca.key" -out "$secrets/ca.crt" 2>/dev/null
# Trap: the key has mode 0600, which blocks the default ACL. This line fixes it.
setfacl -m "u:$proxy_uid:r" "$secrets/ca.key"
# The agent (uid 1000) reads the CA. The CA is public.
chmod 0644 "$secrets/ca.crt"

# The proxy trusts the k3s API with this CA. README.md#read-the-cluster
# No k3s on the host: the folder stays empty, and the proxy starts without the cluster.
install -d -m 0755 "$k3s_ca"
rm -f "$k3s_ca/server-ca.crt"
if [ -e "$k3s_kubeconfig" ]; then
    # TODO: check that this equals /var/lib/rancher/k3s/server/tls/server-ca.crt (sudo cmp) on the next k3s install.
    sed -n 's/^ *certificate-authority-data: //p' "$k3s_kubeconfig" | base64 -d >"$k3s_ca/server-ca.crt" &&
        [ -s "$k3s_ca/server-ca.crt" ] ||
        fail "cannot read the k3s CA from $k3s_kubeconfig"
    chmod 0644 "$k3s_ca/server-ca.crt"
fi

# The Bitwarden access token stays in this script and in bws.
# Must equal the file sources in policy/agent.yaml.
names=(GH_TOKEN CLAUDE_CODE_OAUTH_TOKEN QWEN_API_KEY GITHUB_TOKEN KUBE_TOKEN)
if ! json=$(BWS_ACCESS_TOKEN=$token bws --config-file configs/bws.toml secret list --output json); then
    fail "bws cannot read the secrets (step: token)"
fi
unset token

# One file for each token. The default ACL gives the proxy read access.
for name in "${names[@]}"; do
    value=$(jq -r --arg key "$name" '.[] | select(.key == $key) | .value' <<<"$json")
    [ -n "$value" ] || fail "Bitwarden has no secret $name"
    # No newline at the end: iron-proxy uses the exact content of the file.
    printf '%s' "$value" >"$secrets/$name"
done

# The key of the reload API. Compose gives it to the proxy only.
printf 'IRON_MANAGEMENT_API_KEY=%s\n' "$(openssl rand -hex 32)" >"$secrets/proxy.env"
