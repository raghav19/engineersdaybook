---
status: accepted
---

# The outer flow is a fixed graph with one LLM step

The demo must find the cause of a fault with an LLM. The steps that change the world (the PR, the Slack post) must not depend on the choices of the LLM.

## Decision

- The outer flow is a LangGraph `StateGraph`. Each node is fixed code, except `diagnose`.
- `diagnose` runs a LangChain `create_agent` loop with Claude, the MCP tools and the local tools `chart_diff` and `repo_history`.
- `diagnose` returns structured output: `cause`, `evidence[]` and `edits[]`. A limit of 25 tool calls stops the loop.
- `check_fix`, `open_pr`, `check_health` and `report` are plain nodes. Each side effect has an idempotency key: the thread id.

## Considered options

- **One free LLM agent for all steps.** The LLM could skip the check or open the PR twice. A test cannot fix the order of its steps.
- **An existing ops agent (kagent, HolmesGPT).** They fit a diagnosis. Their approval gates guard changes to the cluster, not a merge in Git. The research note `agentic-aiops-k3s.md` has the evidence.

## Consequences

- A renamed node breaks the threads that wait at it.
- A node can run again on a retry. The branch name `agent-ops/<thread id>` stops a second PR.
- Each change of a step is a code change, not a prompt change.
