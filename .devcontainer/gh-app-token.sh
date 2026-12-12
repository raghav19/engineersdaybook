#!/usr/bin/env bash
# Host side: writes a token of the GitHub App engineersdaybook-agent for the proxy. init.sh and its timer run it.
# Docs: https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-an-installation-access-token-for-a-github-app
set -euo pipefail
cd "$(dirname "$0")"
# Must equal the secrets folder of init.sh.
secrets="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/sandbox-secrets"

# secrets-cleanup deletes ca.crt when the sandbox stops. Then the timer has nothing to do.
[ -f "$secrets/ca.crt" ] || exit 0

# The key stays in memory. Only the token goes into the folder of the proxy.
bws_token=$(systemd-creds --user decrypt --name=bws-token "$HOME/.config/credstore.encrypted/bws-token" -)
key=$(BWS_ACCESS_TOKEN=$bws_token bws --config-file configs/bws.toml secret list --output json |
    jq -r '.[] | select(.key == "GH_APP_AGENT_PRIVATE_KEY") | .value')

# A JWT of the app: header.payload.signature. GitHub accepts it for at most 10 minutes.
# Docs: https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-json-web-token-jwt-for-a-github-app
now=$(date +%s)
header=$(
    cat <<'EOF'
{
  "alg": "RS256",
  "typ": "JWT"
}
EOF
)
# iat is 60 s in the past, against clock drift. iss is the client ID of the app.
payload=$(
    cat <<EOF
{
  "iat": $((now - 60)),
  "exp": $((now + 540)),
  "iss": "Iv23liSEPdTeCpwbX0TD"
}
EOF
)

# Each part of a JWT is base64url: base64 on one line, + becomes -, / becomes _, and no = at the end.
b64url() {
    openssl base64 -A | tr '+/' '-_' | tr -d '='
}
header64=$(printf '%s' "$header" | b64url)
payload64=$(printf '%s' "$payload" | b64url)
# The private key signs "header.payload".
signature64=$(printf '%s.%s' "$header64" "$payload64" | openssl dgst -sha256 -sign <(printf '%s\n' "$key") | b64url)
jwt="$header64.$payload64.$signature64"

github() { curl -fsS -H "Authorization: Bearer $jwt" "https://api.github.com/$1" "${@:2}"; }
installation=$(github repos/raghav19/engineersdaybook/installation | jq -r .id)
# jq -j: no newline at the end, iron-proxy uses the exact content. mv: the proxy never reads a part of the file.
github "app/installations/$installation/access_tokens" -X POST | jq -jr .token >"$secrets/GH_TOKEN.new"
mv "$secrets/GH_TOKEN.new" "$secrets/GH_TOKEN"
