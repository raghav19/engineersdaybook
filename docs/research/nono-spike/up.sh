#!/usr/bin/env bash
# Starts the agent on runc with nono. "Reopen in Container" starts it on gVisor again.
set -euo pipefail
spike=$(cd "$(dirname "$0")" && pwd)
export NONO_SPIKE=$spike NONO_BIN
NONO_BIN=$(cd "$spike" && mise which nono)
# The main checkout: compose.yaml mounts its .git, lifecycle/ and configs/.
cd ~/Projects/engineersdaybook/.devcontainer
nono_profile=$(cd "$spike" && "$NONO_BIN" profile validate claude-profile.json)
echo "$nono_profile"
# Trap: never add -v. The home volume holds the clone and the logins.
docker compose -p sandbox -f compose.yaml -f "$spike/compose.runc.yaml" up -d --no-deps agent
# Compose does not run postStartCommand. The healthcheck waits for its ready file.
docker exec -u agent sandbox-agent-1 bash /run/sandbox/lifecycle/post-start.sh
docker inspect sandbox-agent-1 --format 'runtime={{.HostConfig.Runtime}}'
