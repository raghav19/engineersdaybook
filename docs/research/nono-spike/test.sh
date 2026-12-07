#!/usr/bin/env bash
# Runs live-test.sh in a one-off agent on runc, through the live iron-proxy.
set -euo pipefail
spike=$(cd "$(dirname "$0")" && pwd)
export NONO_SPIKE=$spike NONO_BIN
NONO_BIN=$(cd "$spike" && mise which nono)
cd ~/Projects/engineersdaybook/.devcontainer
docker compose -p sandbox -f compose.yaml -f "$spike/compose.runc.yaml" -f "$spike/compose.test.yaml" \
  run --rm --no-deps -T agent bash /spike/live-test.sh
