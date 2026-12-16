#!/usr/bin/env bash
# PostToolUse hook (asyncRewake) for git push: waits for the CI checks of the commit. Red wakes Claude.
# Flow: https://github.com/raghav19/engineersdaybook/issues/728
set -uo pipefail

# Claude Code sends JSON on stdin, with cwd.
input=$(cat)
cwd=$(jq -r .cwd <<<"$input")
cd "$cwd" || exit 0

# shortcut: the commit of cwd. git -C <dir> push is not seen.
sha=$(git rev-parse HEAD) || exit 0
repo="${GITHUB_REPOSITORY:-raghav19/engineersdaybook}"
url="${GITHUB_API_URL:-https://api.github.com}/repos/$repo/commits/$sha/check-runs?per_page=100"

# 36 polls, 15 s apart, end before the 600 s hook timeout.
for _ in {1..36}; do
  sleep "${CI_WATCH_INTERVAL:-15}"
  runs=$(curl -sSf -H "Authorization: Bearer $GH_TOKEN" "$url") || continue

  # No check run yet: CI did not start, or the branch has no PR.
  total=$(jq '.total_count' <<<"$runs")
  [ "$total" -gt 0 ] || continue

  # Some checks still run.
  running=$(jq '[.check_runs[] | select(.status != "completed")] | length' <<<"$runs")
  [ "$running" -eq 0 ] || continue

  # One line for each check that did not pass.
  failed=$(jq -r '.check_runs[]
    | select(.conclusion != "success" and .conclusion != "skipped" and .conclusion != "neutral")
    | "\(.name) (job_id \(.id))"' <<<"$runs")

  # All checks passed.
  [ -n "$failed" ] || exit 0

  # Claude Code shows stderr to Claude. Exit 2 wakes it.
  cat >&2 <<EOF
CI failed on commit ${sha:0:7}. The failed checks:
$failed

Read each log with the GitHub MCP tool get_job_logs. Fix the cause and push again.
Keep each test and hook as strict as it was.
Do not fix these. Tell the owner: AWS auth or OIDC errors, a missing secret,
a Terraform plan that destroys a resource, a request for a review.
EOF
  exit 2
done
