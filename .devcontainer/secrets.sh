#!/usr/bin/env bash
# The service `secrets` in compose.yaml. `bws run` gives it each Bitwarden secret as a variable.
set -euo pipefail
# The proxy reads the files through its group.
umask 027
cd /tokens

# A restart keeps the CA, because a running proxy still uses it.
if [ ! -s ca.key ]; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
        -subj '/CN=sandbox egress proxy CA' \
        -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -keyout ca.key -out ca.crt 2>/dev/null
    chmod 0640 ca.key
    openssl rand -hex 32 >management-key
fi
install -m 0644 ca.crt /proxy-ca/ca-certificates.crt

# One file for each token. Must equal the file sources in policy/agent.yaml.
for name in CLAUDE_CODE_OAUTH_TOKEN QWEN_API_KEY GITHUB_TOKEN KUBE_TOKEN; do
    [ -n "${!name:-}" ] || { echo "secrets: Bitwarden has no secret $name" >&2; exit 1; }
    printf %s "${!name}" >"$name"
done

github_token() {
    # mv: the proxy never reads a part of the file.
    /run/github-app-token.sh >GH_TOKEN.new && mv GH_TOKEN.new GH_TOKEN && return
    echo "secrets: GitHub gave no token" >&2
    return 1
}

github_token
# The healthcheck in compose.yaml waits for this file. The proxy then starts.
touch ready

# The GitHub token lives 1 hour.
while sleep 1800; do
    until github_token; do sleep 60; done
done
