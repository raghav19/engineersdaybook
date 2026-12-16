#!/usr/bin/env bash
# PostToolUse hook (asyncRewake) for git push: waits for the CI checks of the commit. Red wakes Claude.
# Claude Code stops the hook at its timeout (600 s). Flow: https://github.com/raghav19/engineersdaybook/issues/728
set -uo pipefail

# shortcut: the commit of the session cwd. git -C <dir> push is not seen.
cd "$(jq -r .cwd)" || exit 0
sha=$(git rev-parse HEAD) || exit 0
url="${GITHUB_API_URL:-https://api.github.com}/repos/${GITHUB_REPOSITORY:-raghav19/engineersdaybook}/commits/$sha/check-runs?per_page=100"

# Wait until the commit has checks and all of them are complete.
until runs=$(curl -sSf --retry 3 -H "Authorization: Bearer $GH_TOKEN" "$url") &&
  jq -e '.total_count > 0 and all(.check_runs[]; .status == "completed")' <<<"$runs" >/dev/null; do
  sleep "${CI_WATCH_INTERVAL:-15}"
done

failed=$(jq -r '.check_runs[] | select(.conclusion == "failure") | .name' <<<"$runs")
[ -z "$failed" ] && exit 0

# Exit 2 wakes Claude. Claude reads stderr.
cat >&2 <<EOF
CI failed on commit ${sha:0:7}. The failed checks:
$failed
Read their logs with the GitHub MCP tool get_job_logs. Fix the cause and push again.
Do not fix AWS auth, a missing secret or a Terraform destroy. Tell the owner.
EOF
exit 2
