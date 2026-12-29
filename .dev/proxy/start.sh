#!/usr/bin/env bash
# Starts iron-proxy as your user, in nono. The user service agent-proxy runs it: ../mise.toml
set -euo pipefail
lib=$(dirname "$(dirname "$(realpath "$0")")")

if [ "${1:-}" != --in-nono ]; then
    # In RAM. Only your user can open it, and nono hides it from the agent.
    install -d -m 0700 "$XDG_RUNTIME_DIR/agent-proxy"
    cd "$XDG_RUNTIME_DIR/agent-proxy"
    ulimit -c 0 # A core dump would put real tokens on disk.
    BWS_ACCESS_TOKEN=$(systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token -)
    export BWS_ACCESS_TOKEN PATH=$lib/bin:/usr/bin NONO_NO_UPDATE_CHECK=1
    # nono: a bug in iron-proxy must not open your home folder.
    # `bws run` gives each Bitwarden secret as a variable. HOME: bws keeps its login state in RAM.
    exec nono run -s --allow . --read "$lib" --isolate mounts -- env HOME="$PWD" bws run -- "$lib/proxy/start.sh --in-nono"
fi

# Prints a token of the GitHub App engineersdaybook-agent. It lives 1 hour.
# Docs: https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-json-web-token-jwt-for-a-github-app
base64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
github() { curl -fsS --max-time 20 -H @<(echo "Authorization: Bearer $jwt") "$@"; } # -H @file: the JWT is not in the process list.
github_token() {
    now=$(date +%s)
    jwt=$(printf '{"alg":"RS256","typ":"JWT"}' | base64url)
    jwt+=.$(printf '{"iat":%d,"exp":%d,"iss":"Iv23liSEPdTeCpwbX0TD"}' $((now - 60)) $((now + 540)) | base64url)
    jwt+=.$(printf %s "$jwt" | openssl dgst -sha256 -sign <(echo "$GH_APP_AGENT_PRIVATE_KEY") | base64url)
    url=$(github https://api.github.com/repos/raghav19/engineersdaybook/installation | jq -er .access_tokens_url)
    github -X POST "$url" | jq -ejr .token
}
# After a failure, the old token stays.
renew() { github_token >GH_TOKEN.new && mv GH_TOKEN.new GH_TOKEN; }

# The CA of the proxy. The agent gets only ca.crt.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 -subj '/CN=agent proxy CA' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -keyout ca.key -out ca.crt 2>/dev/null
printf %s "${CLAUDE_CODE_OAUTH_TOKEN:?Bitwarden has no such secret}" >CLAUDE_CODE_OAUTH_TOKEN
until renew; do sleep 10; done
while true; do if renew; then sleep 1800; else sleep 60; fi; done &

# env -i: no secret of Bitwarden is in the environment of the proxy.
exec env -i "$lib/bin/iron-proxy" -config "$lib/proxy/agent.yaml"
