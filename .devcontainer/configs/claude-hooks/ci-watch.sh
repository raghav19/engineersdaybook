#!/usr/bin/env bash
# PostToolUse hook (asyncRewake) for git push: waits for the CI checks of the commit. Red wakes Claude.
# Flow: https://github.com/raghav19/engineersdaybook/issues/728
set -uo pipefail

# Claude Code sends JSON on stdin, with cwd.
input=$(cat)
cd "$(jq -r .cwd <<<"$input")" 2>/dev/null || exit 0
# shortcut: the commit of cwd. git -C <dir> push is not seen.
sha=$(git rev-parse HEAD) || exit 0
repo=$(git remote get-url origin | sed -E 's#^.*github\.com[:/]##; s#\.git$##')
url="${GITHUB_API_URL:-https://api.github.com}/repos/$repo/commits/$sha/check-runs?per_page=100"

# 36 polls, 15 s apart, end before the 600 s hook timeout. A branch with no PR gets no checks.
for _ in $(seq 36); do
  sleep "${CI_WATCH_INTERVAL:-15}"
  runs=$(curl -sSf -H "Authorization: Bearer $GH_TOKEN" "$url") || continue
  jq -e '.total_count > 0 and all(.check_runs[]; .status == "completed")' <<<"$runs" >/dev/null || continue
  failed=$(jq -r '[.check_runs[] | select(.conclusion | IN("success", "skipped", "neutral") | not) | "\(.name) (job_id \(.id))"] | join(", ")' <<<"$runs")
  [ -n "$failed" ] || exit 0
  # Claude Code shows stderr to Claude. Exit 2 wakes it.
  echo "CI failed on commit ${sha:0:7} of $repo: $failed." >&2
  echo "Read each log with the GitHub MCP tool get_job_logs. Fix the cause and push again." >&2
  echo "Keep each test and hook as strict as it was. Do not fix these. Tell the owner:" >&2
  echo "AWS auth or OIDC errors, a missing secret, a Terraform plan that destroys a resource, a review." >&2
  exit 2
done
