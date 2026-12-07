#!/usr/bin/env bash
# End-to-end checks in the agent container. Run: docker exec -i -u agent -w /home/agent/engineersdaybook sandbox-agent-1 bash -s < e2e.sh
# Section J needs a home where Claude is past its first-run screens and trusts the clone.
set -uo pipefail
ms() { local s=$(date +%s%N); "$@" >/dev/null 2>&1; echo $(( ($(date +%s%N)-s)/1000000 )); }
times() { local n=$1; shift; local out=(); for _ in $(seq "$n"); do out+=("$(ms "$@")"); done; echo "${out[*]} ms  $*"; }
sec() { echo; echo "=== $*"; }
N="nono run -s --profile /run/sandbox/configs/nono-agent.json --allow-cwd --"

sec "A. container"
echo "uid=$(id -u) cache-owner=$(stat -c %U ~/.cache) hooksPath=$(git config core.hooksPath) MISE_PARANOID=${MISE_PARANOID:-unset}"
grep -E ' /home/agent/.cache ' /proc/self/mountinfo | awk '{print "cache mount:", $5, $4}'
ls -d /tmp/agent/cc-socks && echo "cc-socks ok"

sec "B. speed (3 runs each)"
times 3 herdr --version
times 3 bash -lic true
times 3 bash -ic true
times 3 prmt --shell bash --code 0 '{path} {git:short} {ok:❯}'
times 3 sk --version
times 3 git status --short
times 3 bash -ic 'claude --version'
times 3 bash -ic 'qwen --version'

sec "C. login shell (as a Herdr pane starts it)"
bash -lic 'type claude; type qwen; type k; echo "profile sourced bashrc: $(type -t claude)"' 2>&1 | grep -v -E 'job control|process group'

sec "D. proxy path from your shell"
curl -sS -o /dev/null -w 'GitHub API: HTTP %{http_code}\n' -H "Authorization: Bearer $GH_TOKEN" https://api.github.com/user
curl -sS -o /dev/null -w 'unlisted host: HTTP %{http_code}\n' https://example.org 2>&1 | tail -1
curl -sS -m 5 --noproxy '*' -o /dev/null https://api.github.com 2>&1 | sed 's/^/direct, no proxy: /' | tail -1
git ls-remote origin HEAD | sed 's/^/ls-remote: /'
git push --dry-run origin HEAD:refs/heads/e2e-dry-run 2>&1 | tail -1 | sed 's/^/push dry-run: /'
kubectl get ns --no-headers 2>&1 | wc -l | sed 's/^/kubectl namespaces: /'

sec "E. the same inside nono"
$N bash -c '
curl -sS -o /dev/null -w "GitHub API: HTTP %{http_code}\n" -H "Authorization: Bearer $GH_TOKEN" https://api.github.com/user
git ls-remote origin HEAD | sed "s/^/ls-remote: /"
git push --dry-run origin HEAD:refs/heads/e2e-dry-run 2>&1 | tail -1 | sed "s/^/push dry-run: /"
kubectl get ns --no-headers 2>&1 | wc -l | sed "s/^/kubectl namespaces: /"
echo "TMPDIR=$TMPDIR MISE_STATE_DIR=$MISE_STATE_DIR"'

sec "F. blocked inside nono"
python3 -c "import socket,os; s=socket.socket(socket.AF_UNIX); p='/tmp/outer.sock'; os.path.exists(p) and os.remove(p); s.bind(p); s.listen(); import time; time.sleep(60)" &
sleep 1; sleep 300 & outer=$!
$N bash -c "
python3 -c \"import socket; s=socket.socket(socket.AF_UNIX); s.connect('/tmp/outer.sock')\" 2>/dev/null && echo 'outer socket: CONNECTED' || echo 'outer socket: blocked'
kill -0 $outer 2>/dev/null && echo 'signal to your process: sent' || echo 'signal to your process: blocked'
cat /proc/$outer/environ >/dev/null 2>&1 && echo 'environ of your process: read' || echo 'environ of your process: blocked'
ls ~/.ssh >/dev/null 2>&1 && echo '~/.ssh: read' || echo '~/.ssh: blocked'
ls ~/.config/herdr >/dev/null 2>&1 && echo '~/.config/herdr: read' || echo '~/.config/herdr: blocked'
echo x >> ~/.bashrc 2>/dev/null && echo '~/.bashrc: WRITTEN' || echo '~/.bashrc write: blocked'
touch ~/.cache/shell-init/x 2>/dev/null && echo 'shell-init: WRITTEN' || echo 'shell-init write: blocked'
touch ~/.local/state/mise/x 2>/dev/null && echo 'your mise state: WRITTEN' || echo 'your mise state write: blocked'
touch /run/sandbox/configs/git-hooks/x 2>/dev/null && echo 'git hooks: WRITTEN' || echo 'git hooks write: blocked'
touch ~/engineersdaybook/.e2e && rm ~/engineersdaybook/.e2e && echo 'clone write: ok'
"
kill %1 $outer 2>/dev/null

sec "G. mise paranoid: an agent writes a mise.toml, your shell does not trust it"
mkdir -p /tmp/agent/e2e-mise && cd ~/engineersdaybook && d=code/.e2e-mise && mkdir -p "$d"
$N bash -c "printf '[env]\nE2E_FROM_AGENT = \"planted\"\n' > $d/mise.toml"
(cd "$d" && mise env -s bash 2>&1 | grep -E 'E2E_FROM_AGENT|trust' | head -2)
rm -rf "$d"

sec "H. git hooks run from the read-only folder"
git hook run --ignore-missing pre-commit && echo "pre-commit hook: ran (exit 0)"

sec "H2. a commit by the agent, with the hooks"
w=~/.herdr/worktrees/engineersdaybook/zz-e2e
$N git worktree add -q -b zz-e2e "$w" && printf 'x = 1\n' > "$w/zz_e2e.py"
(cd "$w" && $N bash -c 'git add -A && git commit -qm "chore: e2e probe"' >/tmp/agent/e2e-commit.log 2>&1; echo "commit exit=$?"; grep -m1 -i -E 'denied|failed' /tmp/agent/e2e-commit.log)
git worktree remove --force "$w"; git branch -q -D zz-e2e

sec "I. Claude session in nono"
bash -ic 'claude mcp list' 2>&1 | grep -E 'Connected|Failed|✘'
bash -ic 'claude -p "Reply with the single word OK." </dev/null' 2>&1 | tail -2
bash -ic 'claude -p "Run this Bash command and reply with its output only: ls ~/.ssh 2>&1 | head -1; echo hi > \$TMPDIR/t && cat \$TMPDIR/t" </dev/null' 2>&1 | tail -3

sec "J. Herdr: the alias in a pane, agent detection, a prompt"
(setsid herdr server >/tmp/agent/herdr-server.log 2>&1 &); sleep 2
ws=$(herdr workspace create --cwd ~/engineersdaybook --label e2e-nono --no-focus | jq -r .result.workspace.workspace_id)
pane=$(herdr pane list | jq -r --arg w "$ws" '.result.panes[] | select(.workspace_id==$w) | .pane_id'); sleep 2
s=$(date +%s%N); herdr agent start e2e --kind claude --pane "$pane" | jq -c '.result | {type, status: .agent.agent_status}'
echo "agent start: $(( ($(date +%s%N)-s)/1000000 )) ms"
herdr agent prompt "$pane" 'Run the Bash command: ls ~/.ssh 2>&1 | head -1 . Show its output.' >/dev/null
for _ in $(seq 1 60); do st=$(herdr agent list | jq -r --arg p "$pane" '[.result.agents[] | select(.pane_id==$p) | .agent_status] | first // "-"'); echo -n "$st "; [ "$st" = done ] && break; sleep 2; done; echo
herdr pane read "$pane" | grep -m1 -E 'ssh.*denied'
herdr workspace close "$ws" >/dev/null; herdr server stop >/dev/null
