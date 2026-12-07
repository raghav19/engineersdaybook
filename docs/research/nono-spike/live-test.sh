#!/usr/bin/env bash
# The proxy and MCP tests. Each test runs without nono, then in nono.
set -uo pipefail
cp -r /usr/share/sandbox/home/. "$HOME/" 2>/dev/null
# The profile grants these folders. nono refuses a grant of a missing path.
mkdir -p "$HOME/.claude" "$HOME/.local/state/mise" "$HOME/.local/state/claude" "$HOME/.local/share/claude" "$HOME/.cache/agent/mise" "$HOME/.cache/pycache" "$HOME/.cache/terraform-providers" "$HOME/.cache/uv" /tmp/agent "$HOME/.npm" "$HOME/.herdr/worktrees" "$HOME/.tokeneconomizer" "$HOME/.plannotator" "$HOME/.agents" "$HOME/.config/herdr" "$HOME/.config/mise" "$HOME/.ssh"
git config --global safe.directory /run/sandbox/source
git clone -q --depth 1 "file:///run/sandbox/source" "$HOME/engineersdaybook"
cd "$HOME/engineersdaybook"
git remote set-url origin "$REPO_URL"
# Trusts the clone, so `claude mcp list` starts the stdio server.
echo '{"projects":{"'"$PWD"'":{"hasTrustDialogAccepted":true}}}' > "$CLAUDE_CONFIG_DIR/.claude.json"
# Claude gets its own temp folder and mise cache. nono lets it write /tmp, not read it.
nono=(env TMPDIR=/tmp/agent MISE_CACHE_DIR=$HOME/.cache/agent/mise /opt/nono/nono run --profile /opt/nono/spike/claude-profile.json --allow-cwd --no-diagnostics --)

# Prints the test name, then the result without nono and in nono.
both() {
  local name=$1; shift
  echo; echo "=== $name"
  echo "--- without nono"; timeout 120 "$@" 2>&1 | tail -8
  echo "--- in nono"; timeout 120 "${nono[@]}" "$@" 2>&1 | grep -v -E '────|Capabilities|^\s+(r|w|r\+w|net)\s|group paths|Applying|nono v|^\s*$' | tail -8
}

both "GitHub API through the proxy (token swap)" \
  curl -sS -o /dev/null -w 'HTTP %{http_code}\n' -H "Authorization: Bearer $GH_TOKEN" https://api.github.com/user
both "git ls-remote" git ls-remote origin HEAD
both "git push --dry-run" git push --dry-run origin HEAD:refs/heads/nono-spike-dry-run
both "kubectl through the proxy" kubectl get namespaces
both "claude mcp list" claude mcp list
both "claude -p through the proxy" claude -p "Reply with the single word OK."
# The managed settings allow mcp__github__get_me, not the kubernetes tools.
both "claude with the github MCP server" \
  claude -p "Call the github MCP tool get_me. Reply with the login only."
both "claude Bash tool" \
  claude -p "Run this Bash command: f=\$(mktemp) && echo hi > \$f && cat \$f. Reply with its output only."
both "kubernetes MCP server starts (stdio)" \
  bash -c 'timeout 10 kubernetes-mcp-server --config /run/sandbox/configs/kubernetes-mcp-server.toml </dev/null; echo "exit $?"'
echo; echo "=== in nono: VS Code style socket and outer home"
"${nono[@]}" bash -c 'ls /home/agent/.ssh >/dev/null 2>&1 && echo SSH-DIR-READ || echo SSH-DIR-BLOCKED; cat /usr/share/sandbox/home/.bashrc >/dev/null && echo SKELETON-READ'

