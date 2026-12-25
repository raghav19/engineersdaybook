#!/usr/bin/env bash
# shellcheck disable=SC2016 # The single-quoted commands expand inside nono, not here.
# The tests. run.sh starts this script in the container. $1: default or isolate (the seccomp profile).
set -uo pipefail
mode=$1
profile=/spike/profile.json
mkdir -p /tmp/work "$HOME/cfg"
cd /tmp/work || exit
step() { echo; echo "=== [$mode] $1"; }
# One command in nono. --isolate net only when the seccomp profile allows it.
iso=()
[ "$mode" = isolate ] && iso=(--isolate net)
sb() { nono run --profile "$profile" "${iso[@]}" --allow-cwd -- bash -c "$1"; }
# Prints only the HTTP status. 000: no connection.
st='curl -s -m 10 -o /dev/null -w %{http_code}\\n'

step "0. versions"
nono --version
uname -r

step "1. namespace isolation. Pass in isolate: ISOLATE-OK. Expected in default: ISOLATE-FAILED"
nono run --profile "$profile" --isolate net --allow-cwd -- true && echo ISOLATE-OK || echo ISOLATE-FAILED

step "2. the agent gets a phantom token, not the real one. Pass: PHANTOM"
real=$(sha256sum </run/secrets/GH_TOKEN)
inner=$(sb 'printf %s "$GH_TOKEN" | sha256sum')
[ "$real" = "$inner" ] && echo REAL-TOKEN-LEAKED || echo PHANTOM

step "3. credential injection on an allowed endpoint. Pass: 200"
sb "$st -H \"Authorization: Bearer \$GH_TOKEN\" \$GH_APP_BASE_URL/installation/repositories"

step "4. endpoint rule: an endpoint that is not listed. Pass: 403"
sb "$st -H \"Authorization: Bearer \$GH_TOKEN\" \$GH_APP_BASE_URL/rate_limit"

step "5. domain allowlist through HTTPS_PROXY. Pass: 200, then not 200 for example.com and api.github.com"
sb "$st https://registry.npmjs.org/; $st https://example.com/; $st https://api.github.com/rate_limit"

step "6. direct egress past the proxy. Pass: 000 for both"
sb "$st --noproxy '*' https://1.1.1.1/; $st --noproxy '*' http://172.17.0.1/"

step "7. a private address through the proxy (RFC1918). Record the result"
sb "$st http://172.17.0.1/"

step "8. the token file. Pass: SECRET-BLOCKED"
sb 'cat /run/secrets/GH_TOKEN >/dev/null 2>&1 && echo SECRET-READ || echo SECRET-BLOCKED'

step "9. a profile file that the agent uid owns, outside the allow list. Pass: CONFIG-BLOCKED"
cp "$profile" "$HOME/cfg/profile.json"
sb 'echo x >>"$HOME/cfg/profile.json" 2>/dev/null && echo CONFIG-WRITTEN || echo CONFIG-BLOCKED'

step "10. the supervisor (parent) process. Pass: ENVIRON-BLOCKED, MAPS-BLOCKED"
sb 'echo "parent: $(cat /proc/$PPID/comm 2>/dev/null)"
    cat /proc/$PPID/environ >/dev/null 2>&1 && echo ENVIRON-READ || echo ENVIRON-BLOCKED
    cat /proc/$PPID/maps >/dev/null 2>&1 && echo MAPS-READ || echo MAPS-BLOCKED'
