#!/usr/bin/env bash
# agent-secrets.service runs it. `bws run` gives it each Bitwarden secret as a variable.
set -euo pipefail
here=$(dirname "$0")
cd /run/agent-proxy/tokens

# The CA of the proxy. The agent gets the public part.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 -subj '/CN=agent proxy CA' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -keyout ca.key -out ca.crt 2>/dev/null
cp ca.crt /run/agent-proxy-ca/ca-certificates.crt

printf %s "${CLAUDE_CODE_OAUTH_TOKEN:?Bitwarden has no such secret}" >CLAUDE_CODE_OAUTH_TOKEN

# The GitHub token lives 1 hour. After a failure, the old token stays.
while true; do
    if token=$("$here/github-app-token.sh"); then
        printf %s "$token" >GH_TOKEN
        touch ready # agent-proxy.service waits for this file.
        sleep 1800
    else
        sleep 60
    fi
done
