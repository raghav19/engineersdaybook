#!/usr/bin/env bash
# The service `secrets` of compose.yaml: gets the tokens and renews the GitHub token.
# Flow: docs/flows.md#start-flow
set -euo pipefail
# The proxy reads the files through its group. No other service mounts /tokens.
umask 027

fail() {
    echo "secrets: $1. See .devcontainer/README.md#troubleshooting" >&2
    exit 1
}

# All secrets of the Bitwarden project, as JSON.
bitwarden() {
    BWS_ACCESS_TOKEN=$(</run/secrets/bws-token) bws --config-file /etc/bws.toml secret list --output json
}

# Prints the secret $1 from the JSON on stdin. Fails if absent or empty.
pick() { jq -ejr --arg key "$1" '.[] | select(.key == $key) | .value | select(. != "")'; }

# Each part of a JWT is base64url: https://datatracker.ietf.org/doc/html/rfc7515#section-2
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# Writes a token of the GitHub App engineersdaybook-agent. It lives 1 hour.
# Docs: https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-an-installation-access-token-for-a-github-app
# Trap: the caller uses `||`, which turns off `set -e` here. Hence each `|| return`.
github_token() {
    local key now unsigned signature id api=https://api.github.com
    key=$(bitwarden | pick GH_APP_AGENT_PRIVATE_KEY) || return
    now=$(date +%s)
    # iat is 60 s in the past, against clock drift. iss: the client ID.
    unsigned=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url).$(
        printf '{"iat":%d,"exp":%d,"iss":"Iv23liSEPdTeCpwbX0TD"}' $((now - 60)) $((now + 540)) | b64url
    ) || return
    signature=$(printf %s "$unsigned" | openssl dgst -sha256 -sign <(printf '%s\n' "$key") | b64url) || return
    local auth=(-fsS --max-time 20 -H "Authorization: Bearer $unsigned.$signature")
    id=$(curl "${auth[@]}" "$api/repos/raghav19/engineersdaybook/installation" | jq -er .id) || return
    curl "${auth[@]}" -X POST "$api/app/installations/$id/access_tokens" | jq -ejr .token >/tokens/GH_TOKEN.new || return
    # mv: the proxy never reads a part of the file.
    mv /tokens/GH_TOKEN.new /tokens/GH_TOKEN
}

trap 'exit 0' TERM INT

# Trap: a running proxy keeps its CA. A restart must not make a new one.
if [ ! -s /tokens/ca.key ]; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
        -subj '/CN=sandbox egress proxy CA' \
        -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -keyout /tokens/ca.key -out /tokens/ca.crt 2>/dev/null
    # openssl gives the key mode 0600. The proxy needs the group.
    chmod 0640 /tokens/ca.key
    # The key of the reload API: `just proxy-reload`.
    openssl rand -hex 32 >/tokens/management-key
fi
# The CA of the agent. It is public, and the agent has another group.
install -m 0644 /tokens/ca.crt /proxy-ca/ca-certificates.crt

# One file for each token. Must equal the file sources in policy/agent.yaml.
json=$(bitwarden) || fail "bws cannot read the secrets. Check the Bitwarden access token"
for name in CLAUDE_CODE_OAUTH_TOKEN QWEN_API_KEY GITHUB_TOKEN KUBE_TOKEN; do
    pick "$name" <<<"$json" >"/tokens/$name" || fail "Bitwarden has no secret $name"
done
unset json

# The last file: the healthcheck in compose.yaml waits for it.
github_token || fail "cannot make the GitHub App token"
echo "secrets: ready"

while true; do
    # `wait` lets the trap stop the service at once.
    sleep 1800 &
    wait $!
    until github_token; do
        echo "secrets: cannot renew the GitHub token. Next try in 1 minute." >&2
        sleep 60 &
        wait $!
    done
done
