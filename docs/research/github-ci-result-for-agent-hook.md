# Read the CI result of a PR from the agent sandbox

Question: Which GitHub API calls give the CI result and the log of a failed check for a PR, with `curl` from the agent sandbox? How long can a Claude Code `asyncRewake` hook wait for them? (#728)

Source: read on 2026-12-16. https://docs.github.com/en/rest/checks/runs and https://docs.github.com/en/rest/actions/workflow-jobs. https://code.claude.com/docs/en/hooks.md ("Timeouts", "Run hooks in the background"). Calls with `curl` and `$GH_TOKEN` in the agent sandbox, through the proxy.

Related notes. I reused their facts and did not read their sources again: [kubernetes-manifest-harness](kubernetes-manifest-harness.md) (section "Async hooks for the live result"), [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md).

Evidence tags: **[doc]** a docs page. **[spike]** a command in the agent sandbox on 2026-12-16. **[repo]** a file in this repo. **[inference]** a conclusion from the facts above it.

## Answer

1. **The hook can do the whole flow with `curl` to `api.github.com`, plus one Azure host for the log text.** PR #746 allows that host.
2. **Print the output of the failed step, not the end of the log.** The end of a job log is the cleanup of the runner. The cause is between the last `##[endgroup]` and the first `##[error]`.
3. **The `timeout` of an `asyncRewake` hook has no documented upper limit.** Claude Code enforces it. A plain `async` hook has no timeout, but it cannot wake an idle session.

## The API calls

| Claim | Source |
|---|---|
| `GET /repos/{owner}/{repo}/pulls?head={owner}:{branch}&state=open` gives the PR of a branch and its `head.sha`. | [spike] PR 746 for branch `ci-watch-log-host` |
| `GET /repos/{owner}/{repo}/commits/{sha}/check-runs` lists the check runs of a commit. Each run has `status` (`queued`, `in_progress`, `completed`, `waiting`, `requested`, `pending`) and `conclusion`. | [doc] checks/runs "List check runs for a Git reference". [spike] HTTP 200 through the proxy |
| `filter=latest` (the default) returns the newest check runs only. A re-run replaces the old result. | [doc] checks/runs, parameter `filter` |
| For a GitHub Actions check run, the check-run `id` is also the job `id`. So the hook can ask for the log with the check-run `id`. | [spike] `GET /actions/jobs/153403246746` returns `check_run_url` `.../check-runs/153403246746` |
| `GET /repos/{owner}/{repo}/actions/jobs/{job_id}/logs` "gets a redirect URL to download a plain text file of logs". "This link expires after 1 minute." | [doc] actions/workflow-jobs "Download job logs for a workflow job" |
| The redirect goes to `productionresultssaNN.blob.core.windows.net`. `NN` changes from run to run. Before PR #746, the proxy refused that host with 403. After PR #746, `curl -L` returns the log with HTTP 200. | [spike] |
| The last lines of a failed job log are the post-job cleanup, for example `Cleaning up orphan processes`. | [spike] the `prek` job of run 49572836438 |
| The output of the failed step comes after the last `##[endgroup]` and before `##[error]Process completed with exit code 1.` In run 49572836438 it was the message of the step "check changes in their own pull request" and the file name `prek.toml`. | [spike] |

## The timeout of the hook

| Claim | Source |
|---|---|
| The default `timeout` of a `command` hook is 600 seconds. The doc gives no upper limit for `timeout`. | [doc] hooks.md "Timeouts" |
| "Once an async hook is running in the background, Claude Code doesn't enforce `timeout` on it. Claude Code still enforces `timeout` on a hook you run with `asyncRewake`." | [doc] hooks.md "Configure an async hook" |
| "An `asyncRewake` hook that exits with code 2 wakes an idle session immediately." A plain `async` hook result waits for the next user interaction. | [doc] hooks.md "Limitations" |
| A `PostToolUse` hook has 10 seconds to finish after the owner ends the turn with `Ctrl+Enter`, "whatever its `timeout`". An async hook does not have this limit. | [doc] hooks.md "PostToolUse after an interrupt" |

## Open points

- The largest `timeout` value that Claude Code accepts is not tested. Test: set `timeout` to 3600 on a hook that sleeps for 700 seconds, then exits 2. The agent must wake.
- Right after a push, the commit can have no check runs yet. The hook must wait for the first check run before it waits for completion. **[inference]** from the order: the push comes first, then GitHub starts the workflow.
