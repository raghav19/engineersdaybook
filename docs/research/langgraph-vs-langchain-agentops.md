# LangGraph vs LangChain for AgentOps on k3s

Question: LangGraph or LangChain: which fits agentic ops on a local k3s cluster better? The use cases are incident triage, approved remediation, durable multi-step runs, MCP tools, and Slack or GitHub output.

Research date: 2026-11-28. Local repo state: `main` at `d0c1c53`.

Versions read (all primary sources):

- `langchain-ai/docs` `main` at `ba020fb` (2026-11-27). This repo is the source of docs.langchain.com. The sandbox proxy blocked docs.langchain.com and langchain-ai.github.io, so I read the `.mdx` source. Each link below is the published URL of the file that I read.
- `langchain-ai/langchain` `main` at `0babe15` (2026-11-27). `langchain` is at **1.5.2**. It depends on `langgraph>=1.2.16,<1.3.0` and `langchain-core>=1.8.0` ([pyproject.toml](https://github.com/langchain-ai/langchain/blob/0babe15/libs/langchain_v1/pyproject.toml)). `langchain-ollama` is at **1.2.0**.
- `langchain-ai/langgraph` `main` at `3e3dbd4` (2026-11-25). `langgraph` is at **1.2.24** and uses the MIT license. `langgraph-cli` is at **0.4.44** (2026-11-25).
- `langchain-ai/langchain-mcp-adapters` `main` at `52a4535` (2026-09-10). The version is **0.3.2**, and the repo is no longer maintained.
- `pydantic/pydantic-ai` release **v2.77.0** (2026-11-27). `temporalio/sdk-python` `main` is at **1.37.0**.

Evidence tags: **[doc]** official docs source. **[src]** code at the commit above. **[inference]** my own conclusion. **UNVERIFIED** means that I found no primary source.

Scope: this note covers the frameworks only. A separate note covers the k8s AIOps tools (k8sgpt, kagent, HolmesGPT): [agentic-aiops-k3s.md](agentic-aiops-k3s.md).

## TL;DR

1. This is not an either/or choice. LangChain 1.x `create_agent` returns a compiled LangGraph graph. LangChain is the agent harness: the model loop, middleware, MCP and model integrations. LangGraph is the runtime: graphs, checkpoints and interrupts. [src] [doc]
2. For ops workflows, build the outer flow in **LangGraph**. Example: fixed "collect diagnostics" step → LLM "decide" → human approval → remediate. You get explicit nodes, a Postgres checkpointer, `interrupt()` and `durability="sync"`. [doc]
3. Use LangChain `create_agent` *inside* one node when you need an open-ended tool loop. Use its `HumanInTheLoopMiddleware` to gate destructive MCP tools. [doc]
4. All of this runs on k3s as a plain Python Deployment plus Postgres, under the MIT license, with no LangSmith key. The managed extras need a LangSmith key or license, and they are proprietary. These extras are Agent Server, its crash sweeper, Studio and cron. [doc] [inference]

## Comparison

| Dimension | LangChain 1.x (`create_agent`) | LangGraph 1.2 | Notes / source |
|---|---|---|---|
| What it owns | Agent harness: prompt, tools, middleware, model integrations, `langchain.mcp` | Low-level runtime: `StateGraph`, nodes and edges, checkpointers, `interrupt`, `Command`, retries and timeouts | `create_agent(...) -> CompiledStateGraph` ([factory.py L895-912](https://github.com/langchain-ai/langchain/blob/0babe15/libs/langchain_v1/langchain/agents/factory.py)). "LangChain's agents are built on top of LangGraph" ([overview](https://docs.langchain.com/oss/python/langchain/overview)). |
| Control flow | A fixed model ↔ tools loop. Middleware hooks change it. | Any graph. Deterministic nodes and LLM nodes mix freely. | LangGraph is "for advanced needs combining deterministic and agentic workflows" ([overview](https://docs.langchain.com/oss/python/langchain/overview)) |
| Durable state | Only through LangGraph: pass `checkpointer=`. Without one, nothing persists. | `InMemorySaver` (bundled), `SqliteSaver` ("experimentation and local"), `PostgresSaver` ("production"), MongoDB, and Redis (JS) | [checkpointers](https://docs.langchain.com/oss/python/langgraph/checkpointers) |
| Durability modes | Same as LangGraph | `"exit"`, `"async"` (default) and `"sync"`. Only `sync` writes each checkpoint before the next step starts. | [checkpointers#durability-modes](https://docs.langchain.com/oss/python/langgraph/checkpointers#durability-modes). Default `"async"` ([pregel/main.py L2715](https://github.com/langchain-ai/langgraph/blob/3e3dbd4/libs/langgraph/langgraph/pregel/main.py)). |
| Crash resume | Same as LangGraph | The library: you call `graph.invoke(None, config)` yourself. Agent Server: a sweeper re-queues runs every 2 min. | [checkpointers](https://docs.langchain.com/oss/python/langgraph/checkpointers), [scalability-and-resilience](https://docs.langchain.com/langsmith/scalability-and-resilience) |
| Human approval | `HumanInTheLoopMiddleware(interrupt_on={tool: ...})`: approve, edit, reject or respond. `when=` predicate. `interrupt_mode="per_call"` (1.4.6). | `interrupt(payload)` anywhere in a node. Resume with `Command(resume=value)` on the same `thread_id`. | [langchain HITL](https://docs.langchain.com/oss/python/langchain/human-in-the-loop), [interrupts](https://docs.langchain.com/oss/python/langgraph/interrupts). The middleware calls `interrupt()` ([human_in_the_loop.py L755](https://github.com/langchain-ai/langchain/blob/0babe15/libs/langchain_v1/langchain/agents/middleware/human_in_the_loop.py)). |
| MCP | `langchain[mcp]>=1.4.0`: `MCPAdapter` on FastMCP, **beta**. It replaces `langchain-mcp-adapters`. | It uses the same tools. Elicitation becomes a LangGraph `interrupt()`. | [mcp](https://docs.langchain.com/oss/python/langchain/mcp), [changelog 2026-09-01](https://docs.langchain.com/oss/python/releases/changelog) |
| Multi-agent | Subagents, handoffs, skills and router patterns, built on `create_agent` | "Custom workflow" pattern, subgraphs as nodes | [multi-agent](https://docs.langchain.com/oss/python/langchain/multi-agent). `langgraph-supervisor` "is no longer actively maintained" ([subagents](https://docs.langchain.com/oss/python/langchain/multi-agent/subagents)). |
| Fault handling | `ToolRetry`, `ModelRetry`, `ModelFallback` and `ToolCallLimit` middleware | Retries, timeouts and error handlers for each node. `RunControl.request_drain()` for SIGTERM. | [middleware dir](https://github.com/langchain-ai/langchain/tree/0babe15/libs/langchain_v1/langchain/agents/middleware), [fault-tolerance](https://docs.langchain.com/oss/python/langgraph/fault-tolerance) |
| License | MIT | MIT. Agent Server and LangSmith are proprietary. | [pyproject](https://github.com/langchain-ai/langgraph/blob/3e3dbd4/libs/langgraph/pyproject.toml), [faq](https://docs.langchain.com/langsmith/faq) |

## Findings by topic

### 1. Relationship

- `create_agent` builds a `StateGraph` and returns `graph.compile(...)`. It also accepts `checkpointer`, `store`, `interrupt_before` and `interrupt_after`. ([factory.py L895, L1909](https://github.com/langchain-ai/langchain/blob/0babe15/libs/langchain_v1/langchain/agents/factory.py)) [src]
- So a LangChain agent can be a node or a subgraph in a LangGraph graph. [inference]
- Docs split: LangChain for "a highly customizable harness". LangGraph for "deterministic and agentic workflows". Deep Agents is a third layer on top of LangChain. ([overview](https://docs.langchain.com/oss/python/langchain/overview)) [doc]

### 2. Durable execution

- Checkpoints are written "at super-step boundaries, not mid-function". A side effect inside a node runs again on retry or resume. "Application code must make those effects idempotent." ([fault-tolerance](https://docs.langchain.com/oss/python/langgraph/fault-tolerance#retry-boundaries-and-idempotency)) [doc]
- `"exit"` mode: "you cannot recover from system failures (like process crashes) mid-execution". `"async"`: "a small risk" of lost checkpoints. `"sync"`: every checkpoint is written before the next step. ([checkpointers](https://docs.langchain.com/oss/python/langgraph/checkpointers#durability-modes)) [doc]
- A crash before the first durable checkpoint looks like a thread that never started. Then `invoke(None, config)` raises `EmptyInputError`. The docs say to record admission in an outbox row before you call `invoke`. ([checkpointers](https://docs.langchain.com/oss/python/langgraph/checkpointers)) [doc]
- Wrap units of work in `@task` so that a resume skips the completed units. ([fault-tolerance](https://docs.langchain.com/oss/python/langgraph/fault-tolerance)) [doc]
- Plain LangChain has no durability of its own. It gets durability only by the `checkpointer=` it passes to LangGraph. [src]

### 3. Human in the loop

- On resume, the node with the `interrupt()` "restarts from the beginning". Code before the `interrupt` runs again. ([interrupts](https://docs.langchain.com/oss/python/langgraph/interrupts)) [doc]
- Do not wrap `interrupt` in try/except. Do not reorder interrupt calls. ([interrupts#rules-of-interrupts](https://docs.langchain.com/oss/python/langgraph/interrupts#rules-of-interrupts)) [doc]
- Static `interrupt_before` is "to debug and test a graph". Dynamic `interrupt()` is the HITL tool. [doc]
- "When approval lives outside the graph" (for example a GitHub PR review): checkpoint the job ID first. On resume, check the external status. Call `interrupt()` again if the job is still pending. [doc]
- Middleware: `reject` for denial. Do not use `respond` to deny side-effecting tools, because the middleware treats its message as a successful result. The `when` predicate runs again on resume and "must return the same result". ([HITL](https://docs.langchain.com/oss/python/langchain/human-in-the-loop)) [doc]
- Fit for "approve before `kubectl apply`" or "approve before a PR": use the graph `interrupt()` for a workflow gate, and the middleware for a tool gate inside a free agent loop. [inference]

### 4. MCP

- `MCPAdapter(target)` infers the transport. A URL means streamable HTTP. A script path means stdio, one subprocess for each adapter. An `MCPConfig` dict means many servers with per-server tool prefixes. ([mcp](https://docs.langchain.com/oss/python/langchain/mcp), [connections](https://docs.langchain.com/oss/python/langchain/mcp/connections)) [doc]
- In `"auto"` mode, an HTTP 404 or 405 falls back to SSE. A legacy sessionful server needs sticky routing. ([connections](https://docs.langchain.com/oss/python/langchain/mcp/connections)) [doc]
- The tools are reentrant: by default there is one MCP session for each tool call. To hold one session for the whole run, keep the adapter open around the run. [doc]
- The adapter puts MCP `destructiveHint` on the tool metadata. The example `destructive_interrupt.py` builds `interrupt_on` from that hint ([example](https://github.com/langchain-ai/langchain/blob/0babe15/libs/langchain_v1/examples/mcp/destructive_interrupt.py)). [src] Do `kubernetes-mcp-server` and the Flux MCP server set this hint on their write tools? UNVERIFIED.
- Only elicitation works. A server that needs sampling or roots fails. ([mcp/tools](https://docs.langchain.com/oss/python/langchain/mcp/tools)) [doc]
- `langchain-mcp-adapters` README: "This repository is no longer actively maintained". Its `MultiServerMCPClient` became `MCPAdapter`. [src]

### 5. Graph control and multi-agent

- In LangGraph, nodes are plain functions, so a deterministic node (PromQL, `kubectl describe`, logs) needs no LLM. Conditional edges and `Command(goto=...)` route on state. ([graph-api](https://docs.langchain.com/oss/python/langgraph/graph-api), [workflows-agents](https://docs.langchain.com/oss/python/langgraph/workflows-agents)) [doc]
- Subgraphs inherit the parent checkpointer by default. ([use-subgraphs#subgraph-persistence](https://docs.langchain.com/oss/python/langgraph/use-subgraphs)) [doc]
- The supervisor pattern now uses LangChain "subagents as tools". [doc]

### 6. Running on k3s

| Option | What you run | Key / license | Source |
|---|---|---|---|
| Your own process | A Python Deployment (worker or FastAPI) + `langgraph` + `PostgresSaver` | None. MIT. You write the resume-on-start loop and the SIGTERM drain. | [checkpointers](https://docs.langchain.com/oss/python/langgraph/checkpointers), [fault-tolerance](https://docs.langchain.com/oss/python/langgraph/fault-tolerance) [inference] |
| `langgraph dev` | In-memory Agent Server + Studio | Docs list a LangSmith API key as a prerequisite. "Designed for development and testing." | [local-server](https://docs.langchain.com/oss/python/langgraph/local-server) |
| Standalone Agent Server | Image `langchain/langgraph-api` (from `langgraph build`) + Postgres + Redis. Helm chart `langgraph-cloud`. | Needs `LANGSMITH_API_KEY` or `LANGGRAPH_CLOUD_LICENSE_KEY`, and egress to `beacon.langchain.com` | [deploy-standalone-server](https://docs.langchain.com/langsmith/deploy-standalone-server), [cli.py L333](https://github.com/langchain-ai/langgraph/blob/3e3dbd4/libs/cli/langgraph_cli/cli.py) |

- Agent Server uses Postgres for threads, runs, checkpoints and the task queue ("exactly once"). Redis is the pub-sub for streams. ([deploy-standalone-server](https://docs.langchain.com/langsmith/deploy-standalone-server)) [doc]
- Set Redis `maxmemory-policy noeviction`. A full Redis "restarts empty, which loses queued runs". ([agent-server-scale](https://docs.langchain.com/langsmith/agent-server-scale)) [doc]
- "Do not run standalone servers in serverless environments. Scale-to-zero may cause task loss". [doc]
- Plan terms do not agree in the docs:
  - "Self-hosted deployments require an Enterprise plan" ([deploy-to-self-hosted-overview](https://docs.langchain.com/langsmith/deploy-to-self-hosted-overview)).
  - The FAQ lists "Free self-hosted" ([faq](https://docs.langchain.com/langsmith/faq)).
  - The Agent Server v0.17 changelog says that servers that validate "with a LangSmith API key instead of a license key… already have every feature".
  - The free use and the billing of a standalone server with a free Developer key are UNVERIFIED. The pricing page was not readable.

### 7. Observability

- LangSmith is hosted and proprietary. "Personal organizations are limited to 5,000 free traces per month until a credit card is added." ([billing](https://docs.langchain.com/langsmith/billing)) [doc]
- Self-hosted LangSmith "is an add-on to the Enterprise plan". ([self-hosted](https://docs.langchain.com/langsmith/self-hosted)) [doc]
- OpenTelemetry: install `langsmith[otel]` and set `LANGSMITH_OTEL_ENABLED=true`. The docs show an OTel Collector fanout to LangSmith *and* other backends. ([trace-with-opentelemetry](https://docs.langchain.com/langsmith/trace-with-opentelemetry)) [doc]
- Langfuse plugs in through LangChain callbacks (`langfuse.langchain.CallbackHandler`), cloud or self-hosted. ([langfuse provider page](https://docs.langchain.com/oss/python/integrations/providers/langfuse)) [doc] The Langfuse license is UNVERIFIED.

### 8. Local LLMs

- `ChatOllama` (`langchain-ollama` 1.2.0) supports tool calling and structured output. Use "an Ollama model that supports tool calling", for example `gpt-oss:20b`. `num_ctx` and `validate_model_on_init` are options. ([ollama](https://docs.langchain.com/oss/python/integrations/chat/ollama), [chat_models.py](https://github.com/langchain-ai/langchain/blob/0babe15/libs/partners/ollama/langchain_ollama/chat_models.py)) [doc] [src]
- FAQ: OSS LLMs "often don't" support tool calling. LangGraph works without tool calling if you parse the output yourself. ([faq](https://docs.langchain.com/langsmith/faq)) [doc]
- Small models (7–14B) pick wrong tools and emit malformed arguments more often. Keep the tool list short. Put diagnostics in deterministic nodes. Use structured output for the "decide" step. [inference, not tested]

### 9. Non-LangChain alternatives (one row each)

| Option | Fit for this use case | Source |
|---|---|---|
| Pydantic AI v2.77 | A typed agent loop with MCP. Durability comes from an external engine: `TemporalDurability`, or DBOS or Prefect. Each model and tool call becomes a durable activity. | [README](https://github.com/pydantic/pydantic-ai/blob/main/README.md), [v2.77.0](https://github.com/pydantic/pydantic-ai/releases/tag/v2.77.0) |
| Temporal (Python SDK 1.37) | A durable workflow engine with code versioning for each run. It needs a Temporal server on the cluster. It has integrations for OpenAI Agents and LangGraph (`temporalio-langgraph`, a separate package now). | [contrib/langgraph](https://github.com/temporalio/sdk-python/tree/main/temporalio/contrib/langgraph) |

## When to use which

| Ops use case | Choice |
|---|---|
| Alert → collect diagnostics → LLM summary → Slack | A LangGraph graph: one deterministic node and one LLM node. `durability="async"` is enough. |
| Propose remediation → human approval → `kubectl apply` or open PR | LangGraph `interrupt()` in its own approval node, `PostgresSaver`, `durability="sync"`, `thread_id` = alert fingerprint |
| Open-ended investigation over many MCP read tools | `create_agent` with `MCPAdapter` tools as one node. `HumanInTheLoopMiddleware` on any write tool. |
| Chat-style "ask the cluster" helper with no workflow | `create_agent` alone, with an optional checkpointer |
| Runs of many hours with strict exactly-once or per-run code versions | Consider Temporal, alone or with LangGraph inside activities |

## Sketch: triage → approve → remediate

SKETCH, NOT TESTED. It targets `langgraph` 1.2.x. Real code opens `PostgresSaver` as a context manager and calls `.setup()`.

```python
class S(TypedDict):
    alert: dict; diag: str; plan: dict; approved: bool; result: str

def collect(s):    # deterministic: read-only MCP or kubectl calls, no LLM
    return {"diag": gather(s["alert"])}

def decide(s):     # LLM step with structured output; posts the plan to Slack
    plan = llm.with_structured_output(Plan).invoke(s["diag"])
    slack.post(plan, dedupe_key=s["alert"]["fingerprint"])  # re-runs on retry
    return {"plan": plan}

def approve(s):    # the node restarts on resume, so keep only the interrupt here
    return {"approved": interrupt({"plan": s["plan"]}) == "approve"}

def remediate(s):  # side effect needs an idempotency key
    return {"result": apply_or_open_pr(s["plan"], key=s["alert"]["fingerprint"])}

g = StateGraph(S)
for n in (collect, decide, approve, remediate): g.add_node(n)
g.add_edge(START, "collect"); g.add_edge("collect", "decide"); g.add_edge("decide", "approve")
g.add_conditional_edges("approve", lambda s: "remediate" if s["approved"] else END)
g.add_edge("remediate", END)
app = g.compile(checkpointer=PostgresSaver.from_conn_string(DB_URI))

cfg = {"configurable": {"thread_id": alert["fingerprint"]}}
app.invoke({"alert": alert}, cfg, durability="sync")  # stops at the interrupt
app.invoke(Command(resume="approve"), cfg)            # from the Slack button handler
app.invoke(None, cfg)                                 # after a pod crash
```

## Risks and gotchas

1. **API churn.** In about 14 months these changes happened:
   - `langchain-mcp-adapters` was replaced by `langchain.mcp`, and `langchain.mcp` is still beta.
   - `langgraph-supervisor` became unmaintained.
   - `langchain-core` 1.6.13 and 1.7.0 changed tool-call streaming in a breaking way.
   - `langchain` 1.5 dropped Python 3.10.
   - HITL `per_call` mode is planned as the default "in the next major release".
   Source: [changelog](https://docs.langchain.com/oss/python/releases/changelog). [doc] Pin minor versions.
2. **Latest code runs against old checkpoints.** "LangGraph applies the latest graph immediately to every thread". If you rename or remove a node, threads paused at it break. New state fields must be `NotRequired`. ([backward-compatibility](https://docs.langchain.com/oss/python/langgraph/backward-compatibility)) [doc] Temporal pins code for each run. [inference]
3. **Re-execution.** Code before an `interrupt()` and partial node work run again. Every Slack post, PR or apply needs an idempotency key, for example the alert fingerprint. [doc]
4. **Licensing and lock-in.** The libraries are MIT. Agent Server, Studio, cron, double-texting and the crash sweeper are LangSmith products. They are proprietary and need a key or license. The plan terms for free self-hosted use are UNVERIFIED. [doc] To avoid lock-in, keep to the library with Postgres, and send traces by OTel or Langfuse. [inference]
5. **Small-model tool calling.** Use deterministic nodes and structured output in place of free tool loops. The HITL `when` predicate must be deterministic. `AutoModeMiddleware`, which blocks risky tool calls, is beta. ([changelog v1.5.0](https://docs.langchain.com/oss/python/releases/changelog)) [doc]
6. **Durability defaults.** The default is `"async"`, not `"sync"`. Set `sync` for the steps that come before a side effect. [src]

## Open questions

1. Can a free Developer-plan `LANGSMITH_API_KEY` run a standalone Agent Server on k3s, and is the use billed? The pricing page was not readable.
2. Do `kubernetes-mcp-server` and the Flux MCP server set `destructiveHint` and `readOnlyHint`? This decides if gating from metadata works.
3. Which Ollama model sizes call tools reliably enough for the "decide" step? No test was run.

## Sources

- Docs source `langchain-ai/docs` at `ba020fb`: `src/oss/langchain/{overview,agents,human-in-the-loop}.mdx`, `src/oss/langchain/mcp/{index,connections,tools}.mdx`, `src/oss/langchain/multi-agent/{index,subagents}.mdx`, `src/oss/langgraph/{checkpointers,fault-tolerance,interrupts,use-subgraphs,workflows-agents,backward-compatibility,local-server}.mdx`, `src/oss/python/releases/changelog.mdx`, `src/oss/python/integrations/chat/ollama.mdx`, `src/oss/python/integrations/providers/langfuse.mdx`, `src/langsmith/{deploy-standalone-server,deploy-to-self-hosted-overview,self-hosted,scalability-and-resilience,agent-server,agent-server-scale,agent-server-changelog,billing,faq,trace-with-opentelemetry}.mdx`, `snippets/code-samples/mcp-{quickstart,transports}-py.mdx`.
- `langchain-ai/langchain` at `0babe15`: `libs/langchain_v1/pyproject.toml`, `langchain/agents/factory.py`, `langchain/agents/middleware/`, `examples/mcp/{README.md,destructive_interrupt.py}`, `libs/partners/ollama/`.
- `langchain-ai/langgraph` at `3e3dbd4`: `libs/langgraph/pyproject.toml`, `langgraph/types.py`, `langgraph/pregel/main.py`, `libs/cli/langgraph_cli/cli.py`. Release `cli==0.4.44`.
- `langchain-ai/langchain-mcp-adapters` at `52a4535`: `README.md`, `pyproject.toml`.
- `pydantic/pydantic-ai`: `README.md`, release `v2.77.0`. `temporalio/sdk-python`: `README.md`, `pyproject.toml`, `temporalio/contrib/langgraph/README.md`.
- Not read (proxy refused): docs.langchain.com, langchain-ai.github.io, langchain.com/pricing.
