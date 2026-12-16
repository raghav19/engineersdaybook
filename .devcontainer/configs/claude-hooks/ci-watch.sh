#!/usr/bin/env bash
# PostToolUse hook (asyncRewake): waits for the CI checks of the pushed PR. A red check wakes Claude.
# Flow: https://github.com/raghav19/engineersdaybook/issues/728
set -uo pipefail

# Claude Code sends JSON on stdin, with cwd, tool_name and tool_input.
input=$(cat)
cd "$(jq -r .cwd <<<"$input")" 2>/dev/null || exit 0

# The if field of the settings lets only git push and the create PR tool through.
# shortcut: git push uses the branch of cwd. git -C <dir> push is not seen.
sha=
if [ "$(jq -r .tool_name <<<"$input")" = "Bash" ]; then
  branch=$(git branch --show-current)
  sha=$(git rev-parse HEAD)
else
  branch=$(jq -r '.tool_input.head // empty' <<<"$input")
fi
[ -n "$branch" ] && [ "$branch" != main ] || exit 0

repo=$(git remote get-url origin | sed -E 's#^.*github\.com[:/]##; s#\.git$##')
api="${GITHUB_API_URL:-https://api.github.com}/repos/$repo"
interval="${CI_WATCH_INTERVAL:-15}"
# Red results in a row. PR 2 of #728 reads it. Outside the work tree, shared by all worktrees.
red="$(git rev-parse --path-format=absolute --git-common-dir)/ci-red-${branch//\//-}"

# curl drops the Authorization header on the redirect to the log host.
get() { curl -sSfL -H "Authorization: Bearer $GH_TOKEN" -H "Accept: application/vnd.github+json" "$api/$1"; }

# Stop when the session closes: Claude Code, the parent, is gone.
while kill -0 "$PPID" 2>/dev/null; do
  # A merged or closed PR is not in the list.
  pr=$(get "pulls?head=${repo%%/*}:$branch&state=open") || { sleep "$interval"; continue; }
  [ "$(jq length <<<"$pr")" -gt 0 ] || exit 0
  head=$(jq -r '.[0].head.sha' <<<"$pr")
  sha=${sha:-$head}
  runs=$(get "commits/$sha/check-runs?per_page=100") || { sleep "$interval"; continue; }
  # The checks start after the push. So a check run proves that GitHub has the new PR head.
  if [ "$(jq .total_count <<<"$runs")" -gt 0 ]; then
    # A newer push starts its own wait.
    [ "$head" = "$sha" ] || exit 0
    # shortcut: a workflow that starts after the others complete is not seen. Add a second poll if one does.
    jq -e 'all(.check_runs[]; .status == "completed")' <<<"$runs" >/dev/null && break
  fi
  sleep "$interval"
done
kill -0 "$PPID" 2>/dev/null || exit 0

failed=$(jq -r '.check_runs[] | select(.conclusion | IN("success", "skipped", "neutral") | not) | [.id, .name, .html_url] | @tsv' <<<"$runs")
if [ -z "$failed" ]; then
  rm -f "$red"
  exit 0
fi
echo red >>"$red"

# Claude Code shows stderr to Claude. Exit 2 wakes it.
{
  echo "CI failed on PR #$(jq -r '.[0].number' <<<"$pr") (branch $branch, commit ${sha:0:7})."
  while IFS=$'\t' read -r id name url; do
    echo
    echo "## $name ($url)"
    # The end of a log is runner cleanup. The cause is the step output before the first ##[error].
    get "actions/jobs/$id/logs" | sed -E 's/^[0-9T:.-]+Z //' |
      awk '/^##\[endgroup\]/ { n = 0; next } { line[n++] = $0 } /^##\[error\]/ { for (i = 0; i < n; i++) print line[i]; exit }' |
      tail -n 60
  done <<<"$failed"
  echo
  echo "Fix the cause and push again. Keep each test and hook as strict as it was."
  echo "Do not fix these. Tell the owner: AWS auth or OIDC errors, a missing secret,"
  echo "a Terraform plan that destroys a resource, a request for a review."
} >&2
exit 2
