#!/usr/bin/env bash
# Starts iron-proxy with the tokens from Bitwarden. The user service agent-proxy runs it: setup.toml
set -euo pipefail
lib=$(dirname "$(dirname "$(realpath "$0")")")

if [ "${1:-}" != --in-nono ]; then
    # In RAM. Only your user can open it, and nono hides it from the agent.
    install -d -m 0700 "$XDG_RUNTIME_DIR/agent-proxy"
    cd "$XDG_RUNTIME_DIR/agent-proxy"
    cp ~/.config/dev-agent/agent.yaml . # `mise -C .dev run proxy` writes it.
    ulimit -c 0 # A core dump would put real tokens on disk.
    BWS_ACCESS_TOKEN=$(systemd-creds --user decrypt --name=bws-token ~/.config/credstore.encrypted/bws-token -)
    export BWS_ACCESS_TOKEN PATH=$lib/bin:/usr/bin NONO_NO_UPDATE_CHECK=1
    # nono: a bug in iron-proxy must not open your home folder.
    # `bws run` gives each Bitwarden secret as a variable. HOME: bws keeps its login state in RAM.
    exec nono run -s --allow . --read "$lib" --isolate mounts -- env HOME="$PWD" bws run -- "$lib/proxy/start.sh --in-nono"
fi

# The CA of the proxy. The agent gets only ca.crt. A restart keeps it, so that a running agent still trusts the proxy.
[ -e ca.key ] || iron-proxy generate-ca

printf %s "${CLAUDE_CODE_OAUTH_TOKEN:?Bitwarden has no such secret}" >CLAUDE_CODE_OAUTH_TOKEN

# The AWS SDK in the proxy takes the role in this file and renews it. Without the secret, only AWS calls fail.
printf %s "${AGENT_AWS_CONFIG:-}" >aws-config

# The token of the GitHub App engineersdaybook-agent lives 1 hour. After a failure, the old token stays.
renew() { "$lib/proxy/github-app-token.sh" >GH_TOKEN.new && mv GH_TOKEN.new GH_TOKEN; }
until renew; do sleep 10; done
while sleep 1800; do until renew; do sleep 60; done; done &

# env -i: no secret of Bitwarden is in the environment of the proxy.
# http2client=0: with HTTP/2, one dead connection blocks each Claude session.
exec env -i GODEBUG=http2client=0 AWS_CONFIG_FILE="$PWD/aws-config" "$lib/bin/iron-proxy" -config agent.yaml
