#!/usr/bin/env bash
# Gets the CA and the tokens, then runs iron-proxy. sandbox-proxy.service runs this script.
# Flow: docs/flows.md#start-flow
set -euo pipefail

fail() {
    echo "sandbox: $1. See .devcontainer/README.md#prerequisites" >&2
    exit 1
}

repo=$(dirname "$(readlink -f "$0")")
# The files in policy/agent.yaml are relative to this folder.
cd "$RUNTIME_DIRECTORY"

# The CA stays after a restart, so a running agent still trusts the proxy.
# A new CA replaces it in the last 30 days (2592000 seconds).
ca=$STATE_DIRECTORY
if ! openssl x509 -in "$ca/ca.crt" -noout -checkend 2592000 >/dev/null 2>&1; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
        -subj '/CN=sandbox egress proxy CA' \
        -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -keyout "$ca/ca.key" -out "$ca/ca.crt" 2>/dev/null
fi
# The agent (uid 1000) reads the CA. The CA is public.
chmod 0644 "$ca/ca.crt"
ln -s "$ca/ca.crt" "$ca/ca.key" .

# The proxy trusts the k3s API with this CA. No k3s: the folder stays empty.
# The kubeconfig is readable (code/agent-ops/README.md). The k3s tls folder can be root-only.
mkdir k3s-ca
if [ -e /etc/rancher/k3s/k3s.yaml ]; then
    yq '.clusters[0].cluster.certificate-authority-data | @base64d' /etc/rancher/k3s/k3s.yaml >k3s-ca/server-ca.crt
fi

# One file for each token. Must equal the file sources in policy/agent.yaml.
json=$(BWS_ACCESS_TOKEN=$(<"$CREDENTIALS_DIRECTORY/bws-token") bws --config-file "$repo/configs/bws.toml" secret list --output json) ||
    fail "bws cannot read the secrets"
for name in CLAUDE_CODE_OAUTH_TOKEN QWEN_API_KEY GITHUB_TOKEN KUBE_TOKEN; do
    # -e: fails if the secret is absent.
    value=$(jq -re --arg key "$name" '.[] | select(.key == $key) | .value' <<<"$json") ||
        fail "Bitwarden has no secret $name"
    # No newline at the end: iron-proxy uses the exact content of the file.
    printf '%s' "$value" >"$name"
done
unset json value
"$repo/gh-app-token.sh" || fail "cannot make the GitHub App token"

# The key of the reload API. ExecReload in sandbox-proxy.service reads the file.
IRON_MANAGEMENT_API_KEY=$(openssl rand -hex 32)
export IRON_MANAGEMENT_API_KEY
printf 'Authorization: Bearer %s' "$IRON_MANAGEMENT_API_KEY" >reload-header

# Tells systemd when the proxy answers. Then, each minute: makes a new GitHub token if the token is 30 minutes old.
# Stops the proxy 5 minutes after the sandbox stops. The bridge is up only while a container runs.
(
    until curl -fs -o /dev/null http://127.0.0.1:18083/healthz; do sleep 0.2; done
    systemd-notify --ready
    idle=
    while sleep 60; do
        [ -z "$(find GH_TOKEN -mmin +30)" ] || "$repo/gh-app-token.sh" || true
        if [ "$(cat /sys/class/net/sandbox0/operstate)" = up ]; then
            idle=0
        elif [ -n "$idle" ] && [ $((idle += 1)) -ge 5 ]; then
            kill $$
        fi
    done
) &
exec iron-proxy -config "$repo/policy/agent.yaml"
