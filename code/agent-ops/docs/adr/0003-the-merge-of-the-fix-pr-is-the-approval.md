---
status: accepted
---

# The merge of the fix PR is the approval

The agent proposes a change. A human must approve it before it reaches the cluster. The demo has no public URL, so it cannot receive a click or a webhook.

## Decision

- The agent opens a fix PR. A human reviews and merges it. The merge is the approval.
- The agent has no merge call.
- The graph pauses at `wait_merge` with `interrupt()`. The checkpoint stays in Postgres.
- One resumer loop in the agent pod polls every 60 s. It reads all fix PRs with one GitHub call and the Flux objects with one MCP call. It resumes each thread whose condition is true.
- The same loop serves `wait_reconcile`. After 15 min without an applied commit, the agent reports "not applied".
- The wait for the reconcile reads the Flux status. It does not use a Flux success event, because the event of a HelmRelease may not name the Git commit.

## Considered options

- **Slack buttons.** The click needs a public URL.
- **A GitHub webhook for "PR merged".** It needs a public URL. It is a later upgrade.
- **A Flux success event for the reconcile.** The event may not name the commit, so the agent cannot match it to a thread.

## Consequences

- The time from the merge to the report is the poll (up to 60 s), the Flux interval (1 min) and the check.
- A paused thread costs no process. The cost of the wait does not grow with the number of threads.
- The resumer has no leader election, so the agent stays at one replica.
