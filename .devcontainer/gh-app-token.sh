#!/usr/bin/env bash
# Host side: writes a new token of the GitHub App engineersdaybook-agent for the proxy. init.sh and the timer run it.
# Docs: https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-json-web-token-jwt-for-a-github-app
set -euo pipefail
cd "$(dirname "$0")"

# The app. The client ID is not secret.
client_id=Iv23liSEPdTeCpwbX0TD
repo=raghav19/engineersdaybook
credential="$HOME/.config/credstore.encrypted/bws-token"
# Must equal the secrets folder of init.sh.
secrets="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/sandbox-secrets"

fail() {
    echo "gh-app-token: $1" >&2
    exit 1
}

# secrets-cleanup deletes ca.crt when the sandbox stops. Then there is nothing to refresh.
[ -f "$secrets/ca.crt" ] || exit 0

b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# The key stays in memory. Only the token goes into the folder that the proxy reads.
bws_token=$(systemd-creds --user decrypt --name=bws-token "$credential" -) ||
    fail "cannot open the Bitwarden token"
# The same lookup by name as init.sh.
key=$(BWS_ACCESS_TOKEN=$bws_token bws --config-file configs/bws.toml secret list --output json |
    jq -r '.[] | select(.key == "GH_APP_AGENT_PRIVATE_KEY") | .value') ||
    fail "bws cannot read the secrets"
unset bws_token
[ -n "$key" ] || fail "Bitwarden has no secret GH_APP_AGENT_PRIVATE_KEY"

# GitHub accepts a JWT for at most 10 minutes. iat is 60 s in the past, against clock drift.
now=$(date +%s)
header=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)
payload=$(printf '{"iat":%d,"exp":%d,"iss":"%s"}' "$((now - 60))" "$((now + 540))" "$client_id" | b64url)
signature=$(printf '%s.%s' "$header" "$payload" | openssl dgst -sha256 -sign <(printf '%s\n' "$key") | b64url)
jwt="$header.$payload.$signature"
unset key

api() {
    curl -fsS -H "Authorization: Bearer $jwt" -H "Accept: application/vnd.github+json" \
        -H "X-GitHub-Api-Version: 2022-11-28" "$@"
}
installation=$(api "https://api.github.com/repos/$repo/installation" | jq -r .id) ||
    fail "the app is not installed on $repo"
# The token lives 1 hour. The timer makes a new one every 30 minutes.
token=$(api -X POST "https://api.github.com/app/installations/$installation/access_tokens" | jq -r .token) ||
    fail "GitHub refused a new token"

# No newline at the end: iron-proxy uses the exact content. The mv makes the proxy never read a part of the file.
printf '%s' "$token" >"$secrets/GH_TOKEN.new"
mv "$secrets/GH_TOKEN.new" "$secrets/GH_TOKEN"
