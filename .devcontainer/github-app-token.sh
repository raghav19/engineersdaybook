#!/usr/bin/env bash
# Prints a token of the GitHub App engineersdaybook-agent. secrets.sh runs it.
# Docs: https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-json-web-token-jwt-for-a-github-app
set -euo pipefail

base64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# Signs a JWT with the private key of the app. iss: the client ID.
now=$(date +%s)
jwt=$(printf '{"alg":"RS256","typ":"JWT"}' | base64url)
jwt+=.$(printf '{"iat":%d,"exp":%d,"iss":"Iv23liSEPdTeCpwbX0TD"}' $((now - 60)) $((now + 540)) | base64url)
jwt+=.$(printf %s "$jwt" | openssl dgst -sha256 -sign <(echo "$GH_APP_AGENT_PRIVATE_KEY") | base64url)

# Gets a token for the JWT. -H @file: the JWT is not in the process list.
github() { curl -fsS --max-time 20 -H @<(echo "Authorization: Bearer $jwt") "$@"; }
url=$(github https://api.github.com/repos/raghav19/engineersdaybook/installation | jq -er .access_tokens_url)
github -X POST "$url" | jq -ejr .token
