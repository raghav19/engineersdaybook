#!/usr/bin/env bash
# Copies .dev to root-owned folders and starts the proxy. Run it again after each edit: README.md
set -euo pipefail
here=$(dirname "$(realpath "$0")")
lib=/usr/local/lib/dev-agent

# The package, with the programs of mise.toml.
rm -rf "$lib"
mkdir -p "$lib/bin" /etc/claude-code
cp -R "$here"/* "$lib"
for tool in nono iron-proxy bws jq lazygit; do
    cp "$(runuser -u "${SUDO_USER:?run this with sudo}" -- mise -C "$here" which "$tool")" "$lib/bin/$tool"
done
chmod -R u=rwX,go=rX "$lib"

# The rules and the MCP servers of Claude Code.
cp "$lib"/claude/managed-{settings,mcp}.json /etc/claude-code/

# The proxy.
id agent-proxy &>/dev/null || useradd --system --shell /usr/bin/nologin agent-proxy
cp "$lib"/proxy/*.service /etc/systemd/system/
systemctl daemon-reload
systemctl enable agent-secrets agent-proxy
systemctl restart agent-secrets agent-proxy
