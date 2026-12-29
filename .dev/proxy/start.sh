#!/usr/bin/env bash
# Starts iron-proxy with the tokens from Bitwarden. The user service agent-proxy runs it: setup.toml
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

# The CA of the proxy. The agent gets only ca.crt. A restart keeps it, so that a running agent still trusts the proxy.
[ -e ca.key ] || iron-proxy generate-ca

printf %s "${CLAUDE_CODE_OAUTH_TOKEN:?Bitwarden has no such secret}" >CLAUDE_CODE_OAUTH_TOKEN

# The role of aws_auth in agent.yaml. The AWS SDK in the proxy takes the role and renews it. Without these secrets, only AWS calls fail.
cat >aws-config <<EOF
[default]
region = us-east-1
role_arn = ${AGENT_AWS_ROLE_ARN:-}
source_profile = key
[profile key]
aws_access_key_id = ${AGENT_AWS_ACCESS_KEY_ID:-}
aws_secret_access_key = ${AGENT_AWS_SECRET_ACCESS_KEY:-}
EOF

# The token of the GitHub App engineersdaybook-agent lives 1 hour. After a failure, the old token stays.
renew() { "$lib/proxy/github-app-token.sh" >GH_TOKEN.new && mv GH_TOKEN.new GH_TOKEN; }
until renew; do sleep 10; done
while sleep 1800; do until renew; do sleep 60; done; done &

# env -i: no secret of Bitwarden is in the environment of the proxy.
exec env -i AWS_CONFIG_FILE="$PWD/aws-config" "$lib/bin/iron-proxy" -config "$lib/proxy/agent.yaml"
