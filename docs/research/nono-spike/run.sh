#!/usr/bin/env bash
# Runs inside.sh in a throwaway agent container. Note: ../agent-sandbox-nono-for-claude.md
set -euo pipefail
cd "$(dirname "$0")"
# This folder's mise.toml pins nono.
nono=$(mise which nono)
image=$(docker inspect sandbox-agent-1 --format '{{.Image}}')
# Same hardening as the agent service. Default seccomp and AppArmor profiles.
docker run --rm --runtime "${RUNTIME:-runc}" --user agent --cap-drop ALL \
  --security-opt no-new-privileges --read-only --tmpfs /tmp --network none \
  `# nono writes its session state in the home. The agent service mounts a volume there.` \
  --tmpfs /home/agent:mode=1777 \
  -v "$nono":/usr/local/bin/nono:ro -v "$PWD":/spike:ro \
  --entrypoint bash "$image" /spike/inside.sh
