#!/usr/bin/env bash
# Runs inside.sh twice in a throwaway agent container on rootful Docker: with the default seccomp profile,
# then with one change for nono --isolate. Note: ../nono-native-devcontainer.md
set -euo pipefail
cd "$(dirname "$0")"
image=${IMAGE:-$(docker inspect sandbox-agent-1 --format '{{.Image}}')}
secrets="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/sandbox-secrets"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# The Docker default seccomp profile, pinned to the tag seccomp/v0.3.0 of moby/profiles.
curl -fsSL -o "$work/default.json" \
  https://raw.githubusercontent.com/moby/profiles/4b8214fc4971e06172938a1f1554ccff6647ee80/seccomp/default.json
# The one change: unshare and setns without CAP_SYS_ADMIN. Without it, nono --isolate fails.
jq '.syscalls += [{"names": ["unshare", "setns"], "action": "SCMP_ACT_ALLOW"}]' "$work/default.json" >"$work/isolate.json"
# Same hardening as the agent service, on the default bridge network (not internal).
run() {
  docker run --rm --user agent --cap-drop ALL \
    --security-opt no-new-privileges --security-opt "seccomp=$work/$1.json" \
    --read-only --tmpfs /tmp --tmpfs /home/agent:mode=1777 \
    -v "$secrets/GH_TOKEN":/run/secrets/GH_TOKEN:ro \
    -v "$PWD":/spike:ro \
    --entrypoint bash "$image" /spike/inside.sh "$1"
}
run default
run isolate
