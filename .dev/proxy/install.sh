#!/usr/bin/env bash
# Installs the agent proxy as two system services. Run it with sudo from your own clone: ../README.md
set -euo pipefail

here=$(dirname "$(realpath "$0")")
sandbox=$here/../../.devcontainer
tools=$(getent passwd "${SUDO_USER:?run this with sudo}" | cut -d: -f6)/.local/share/mise/installs
lib=/usr/local/lib/agent-proxy
[ -s /etc/credstore.encrypted/bws-token ] || { echo "install: make the credential first. See $here/../README.md" >&2; exit 1; }

id agent-proxy >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/bin/nologin agent-proxy

# Root owns the copies, so no program of your user can change them.
install -d "$lib" /etc/agent-proxy
install -m 0755 "$sandbox"/{secrets.sh,github-app-token.sh} "$tools/bitwarden-secrets-manager/2.1/bws" "$tools/jq/1.8/jq" "$tools/github-ironsh-iron-proxy/0.61.0/iron-proxy" "$lib"
install -m 0644 "$sandbox/configs/bws.toml" /etc/agent-proxy/

# The policy is the one of the devcontainer. Only the address and the token folder differ.
for file in agent.yaml aws-config; do
    sed -e 's#/run/secrets#/run/agent-proxy/tokens#g' -e 's#10\.200\.0\.2:18080#127.0.0.1:18080#' "$sandbox/policy/$file" >"/etc/agent-proxy/$file"
done

install -m 0644 "$here"/agent-{secrets,proxy}.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable agent-secrets agent-proxy
systemctl restart agent-secrets agent-proxy
systemctl --no-pager --lines 0 status agent-secrets agent-proxy
