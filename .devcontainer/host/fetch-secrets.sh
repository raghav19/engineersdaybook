#!/usr/bin/env bash
# ExecStartPre of sandbox-proxy.container. It writes the CA and the tokens of the proxy.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."

# systemd makes this folder in RAM and deletes it when the unit stops.
secrets=${RUNTIME_DIRECTORY:?Start this script through sandbox-proxy.service}
# Container uid 10001 of the proxy, with a subuid range that starts at 100000.
proxy_uid=110000

fail() {
    echo "sandbox-proxy: $1. See .devcontainer/README.md#prerequisites" >&2
    exit 1
}

# The default ACL (d:) gives the proxy read access to each new file.
setfacl -m "u:$proxy_uid:rx,d:u:$proxy_uid:rx" "$secrets"

# A restart of the proxy keeps the folder, and so the CA.
# The agent trusts only ca.crt.
if [ ! -e "$secrets/ca.crt" ]; then
    # A running agent has the old CA. Without this stop, all its TLS calls fail.
    podman stop --ignore sandbox-agent >/dev/null
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
        -subj '/CN=sandbox egress proxy CA' \
        -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -keyout "$secrets/ca.key" -out "$secrets/ca.crt" 2>/dev/null
    # Trap: the key has mode 0600, which blocks the default ACL. This line fixes it.
    setfacl -m "u:$proxy_uid:r" "$secrets/ca.key"
    # The agent reads the CA. The CA is public.
    chmod 0644 "$secrets/ca.crt"
fi

# The proxy trusts the k3s API with this CA. No k3s: the folder stays empty.
mkdir -p "$secrets/k3s-ca"
if [ -e /etc/rancher/k3s/k3s.yaml ]; then
    yq '.clusters[0].cluster.certificate-authority-data | @base64d' /etc/rancher/k3s/k3s.yaml >"$secrets/k3s-ca/server-ca.crt"
fi

# Must equal the file sources in policy/agent.yaml. gh-app-token.sh writes GH_TOKEN.
names=(CLAUDE_CODE_OAUTH_TOKEN QWEN_API_KEY GITHUB_TOKEN KUBE_TOKEN)
# Trap: LoadCredentialEncrypted= in the unit blocks each later start after a stop during the decrypt.
token=$(systemd-creds --user decrypt --name=bws-token "$HOME/.config/credstore.encrypted/bws-token" -) ||
    fail "cannot open the Bitwarden token"
json=$(BWS_ACCESS_TOKEN=$token bws --config-file configs/bws.toml secret list --output json) ||
    fail "bws cannot read the secrets"
unset token
for name in "${names[@]}"; do
    value=$(jq -r --arg key "$name" '.[] | select(.key == $key) | .value' <<<"$json")
    [ -n "$value" ] || fail "Bitwarden has no secret $name"
    # No newline at the end: iron-proxy uses the exact content of the file.
    printf '%s' "$value" >"$secrets/$name"
done

# The key of the reload API: just proxy-reload.
printf 'IRON_MANAGEMENT_API_KEY=%s\n' "$(openssl rand -hex 32)" >"$secrets/proxy.env"
