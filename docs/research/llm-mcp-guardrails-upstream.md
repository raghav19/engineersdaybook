# Guardrails for LLM and MCP traffic at the gateway: upstream Kubernetes APIs and Envoy options

Question: Which upstream Kubernetes APIs or integrations exist, or are in progress, for guardrails on LLM and MCP traffic at the gateway? What can the GPU inference lab (`code/gpu-inference/`) use with Envoy AI Gateway v1.3.0 in place of the agentgateway prompt guards?

Related: [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): Envoy AI Gateway v1.3.0, MCPRoute and the Envoy Gateway extension points.
Related: [agentgateway-security-policies](agentgateway-security-policies.md): the agentgateway prompt guards that this note compares against.
Related: [gpu-inference-stack](gpu-inference-stack.md): GIE v1.6.2. This note adds where the body-based router went.

Research date: 2026-12-09.

Evidence tags: [src] a source file, a release, an issue or a pull request on GitHub that was opened. [unverified] no primary source was opened.

This research used only GitHub hosts: `api.github.com`, `raw.githubusercontent.com` and the GitHub MCP tools. The sandbox blocked no host. This research did not open `builtonenvoy.io` or `gateway-api.sigs.k8s.io`.

## Summary

| Item | Status on 2026-12-09 | Version or commit | Date | API for guardrails |
|---|---|---|---|---|
| WG AI Gateway: payload processing | Proposal (`Proposed`) | `afaf86d` | 2026-07-03 | None. A `PayloadProcessor` CRD exists only in a draft prototype PR. |
| WG AI Gateway: egress gateways | Proposal (`Proposed`) | `818e93f` | 2026-03-30 | None. It defers processors to payload processing. |
| Gateway API GEP-5091 Payload Processing | Provisional PR closed, not merged | PR #5092 | 2026-11-24 | None |
| Gateway API GEP-5224 Pre-Routing Filters | `Experimental`, released | v1.7.0 | 2026-10-29 | A listener filter phase. Types: `ExternalAuth` and `ExtensionRef` only. |
| Gateway API GEP Firewall (#3614) | Idea (open issue). The provisional PR #4148 closed, not merged. | - | 2026-01-06 | None |
| GIE body-based router (BBR) | Moved to `llm-d/llm-d-inference-payload-processor` | v1.1.0 | 2026-12-03 | No CRD. An ExtProc server with plugins. No guardrail plugin. |
| GIE pluggable BBR proposal | Draft | `7eabe43` | 2026-04-05 | Phase 4 names a guardrail plugin interface. |
| kube-agentic-networking | Released, experimental | v0.2.0 | 2026-09-01 | `XAccessPolicy` v1alpha1: MCP tool and parameter authorization, CEL, `ExternalAuth`. No content checks. |
| Agent Router `GuardrailPolicy` | Open PR, not merged | PR #2696 | updated 2026-11-30 | A CRD that targets `AIServiceBackend` |
| Agent Router `MCPBackendExtensionPolicy` | Open design PR | PR #3066 | 2026-11-22 | A CRD that attaches dynamic modules to MCP backends |
| Built On Envoy guardrail filters | Released | v0.7.0 | 2026-10-14 | Envoy dynamic modules: Bedrock Guardrails, Azure Content Safety |

## 1. Kubernetes WG AI Gateway

- The repo `kubernetes-sigs/wg-ai-gateway` has the new name `kubernetes-sigs/ai-gateway` (the API returns `301`) [src].
- The WG owns no code. "Any code contained in this repo is a prototype only and NOT suitable for anything resembling production" ([README](https://github.com/kubernetes-sigs/ai-gateway/blob/main/README.md)) [src].
- A WG proposal goes to a SIG. The statuses are `Proposed`, `InProgress`, `Succeeded` and `WithDrawn` ([proposals README](https://github.com/kubernetes-sigs/ai-gateway/blob/main/proposals/README.md)) [src].

### Payload processing (proposal 7)

From [`7-payload-processing.md`](https://github.com/kubernetes-sigs/ai-gateway/blob/main/proposals/7-payload-processing.md), status `Proposed`, last commit `afaf86d` on 2026-07-03 [src]:

- The goal: standard declarative APIs to process the full HTTP payload (headers and body). The user stories include prompt guards, PII checks on requests, checks on responses, and MCP payloads.
- The plan: a GEP for a `PayloadProcessor` resource in Gateway API with policy attachment (GEP-713). Then example "GuardRails" extensions, with a review by SIG Security.
- The draft CRD has an ordered list of 1 to 16 processors. A processor is `InProcess` (CEL in the data plane) or `ExtProcess` (an external gRPC service). Each one has `failureMode: FailClosed` (default) or `FailOpen`. The phases are `PreRouting` and `PostRouting`.
- Open question: the wire protocol of `ExtProcess` is not standard. "Implementations MAY use Envoy's ext_proc".
- The proof of concept uses agentgateway ([PR #56](https://github.com/kubernetes-sigs/ai-gateway/pull/56)). The PR is open, marked `[WIP]` and `lifecycle/rotten`. It was created on 2026-05-22 [src].

### Egress gateways (proposal 10)

From [`10-egress-gateways.md`](https://github.com/kubernetes-sigs/ai-gateway/blob/main/proposals/10-egress-gateways.md), status `Proposed`, last commit `818e93f` on 2026-03-30 [src]:

- A `Backend` resource describes an outside destination, for example `api.openai.com`, with TLS and a credential.
- A `Backend` can refer to processors in `spec.extensions[]`. The proposal does not define what a processor does. It points to the payload processing proposal for "PII redaction, prompt injection detection, content filtering".
- The prototype CRD `XBackendDestination` is in the group `ainetworking.prototype.x-k8s.io` (`prototypes/backend-control-plane`) [src].
- In Gateway API, the issue "GEP: Gateways for egress" ([#5489](https://github.com/kubernetes-sigs/gateway-api/issues/5489)) was opened on 2026-11-25. It is open and `needs-triage` [src].

### Multi-stage routing (proposal 62)

- Status `Proposed`, last commit `089dd8b` on 2026-09-03. It defines no payload vocabulary of its own. It reuses the payload processing GEP ([`62-multi-stage-routing.md`](https://github.com/kubernetes-sigs/ai-gateway/blob/main/proposals/62-multi-stage-routing.md)) [src].

Answer for item 1: the WG defines no released API for guardrails. No CRD and no Gateway API field exists outside prototypes.

## 2. Gateway API and the Inference Extension

### GEP-5091: Payload Processing

- The provisional PR [#5092](https://github.com/kubernetes-sigs/gateway-api/pull/5092) was closed on 2026-11-24 and not merged [src].
- The reason, in a comment: "it was decided to split this GEP into several GEPs, the first of them is Pre-Routing Filters" [src].
- A reviewer supported payload processing in Gateway API. The reviewer asked to remove the API details and agree on the use cases first (comment of 2026-08-24) [src].
- The issue [#5091](https://github.com/kubernetes-sigs/gateway-api/issues/5091) is open [src].

### GEP-5224: Pre-Routing Filters

From [`geps/gep-5224`](https://github.com/kubernetes-sigs/gateway-api/tree/main/geps/gep-5224) and the [v1.7.0 release](https://github.com/kubernetes-sigs/gateway-api/releases/tag/v1.7.0) [src]:

- Status `Experimental` (commit `c5cb067`, 2026-10-07). Released in Gateway API v1.7.0 on 2026-10-29 with the feature name `GatewayListenerFilters`.
- The GEP is one of three parts of GEP-5091: pre-routing filters (this GEP), body-based routing and modification, and external callouts "via a defined wire protocol".
- The API: `Listener.filters.requests []ListenerFilter` in the experimental channel (`apis/v1/gateway_types.go` at v1.7.0). The type enum is `ExternalAuth` and `ExtensionRef` only. The listener protocol must be `HTTP` or `HTTPS`.
- Out of scope of this GEP: body processing and the wire protocol of external processing.
- A search of the issues on 2026-12-09 found no GEP for "external callouts" [src].

### Firewall GEP

- The issue [#3614](https://github.com/kubernetes-sigs/gateway-api/issues/3614) is open (`lifecycle/frozen`). Its user stories are L3, L4 and L7 rules, for example to block XSS [src].
- The provisional PR [#4148](https://github.com/kubernetes-sigs/gateway-api/pull/4148) was closed on 2026-01-06 and not merged [src].

### Gateway API Inference Extension (GIE)

- The latest release is v1.6.2, published on 2026-09-17 [src].
- The README at v1.6.2: the body-based router (BBR) moved to [`llm-d/llm-d-inference-payload-processor`](https://github.com/llm-d/llm-d-inference-payload-processor). The endpoint picker moved to `llm-d/llm-d-router` [src].
- The proposal [1964 Pluggable BBR Framework](https://github.com/kubernetes-sigs/gateway-api-inference-extension/blob/main/docs/proposals/1964-pluggable-bbr-framework/README.md) has the status "Draft" (last commit `7eabe43`, 2026-04-05). Its phase 4 is "Introduce an interface for guardrail plugin, introduce simple reference implementation" [src].

### llm-d Inference Payload Processor (IPP)

From the [README at v1.1.0](https://github.com/llm-d/llm-d-inference-payload-processor/blob/v1.1.0/README.md) [src]:

- v1.1.0 was published on 2026-12-03. v1.0.0 was published on 2026-10-20. License Apache-2.0.
- IPP is an Envoy ExtProc service. It can read and change the headers and the body of requests and responses. All behavior comes from plugins in a YAML `PayloadProcessorConfig`.
- The Helm chart connects IPP to the proxy for Istio (an `EnvoyFilter`) and GKE (a `GCPRoutingExtension`). With `None`, you connect it yourself. The chart has no Envoy Gateway mode.
- The in-tree plugins are for model routing, model selection and data collection. The file tree has no guardrail, moderation or PII plugin [src]. A plugin that returns an error stops the request ([create_new_plugin.md](https://github.com/llm-d/llm-d-inference-payload-processor/blob/v1.1.0/docs/create_new_plugin.md)) [src].

Answer for item 2: Gateway API released only the pre-routing phase (GEP-5224). Body processing and external callouts have no GEP yet. GIE moved BBR out. The successor IPP is an ExtProc framework with no guardrail plugin.

## 3. SIG Network agentic networking

From [`kubernetes-sigs/kube-agentic-networking`](https://github.com/kubernetes-sigs/kube-agentic-networking) [src]:

- v0.2.0 was published on 2026-09-01. v0.1.0 was published on 2026-06-17.
- The API is `XAccessPolicy` in the group `agentic.networking.x-k8s.io`, version `v1alpha1` (`api/v1alpha1/accesspolicy_types.go` at v0.2.0). `XBackend` is `v0alpha0`.
- `targetRefs`: the "Core" kind is `Gateway`.
- `action` is `Allow` or `ExternalAuth`. `ExternalAuth` uses the Gateway API `HTTPExternalAuthFilter`. It runs before the `Allow` policies.
- A rule source is a `ServiceAccount` or a `SPIFFE` ID. A rule can match HTTP methods, paths, headers, hosts, ports, a CEL expression, and MCP attributes.
- The MCP methods include `tools/call`, `tools/list`, `prompts/get` and `resources/read`. v0.2.0 added "L7 parameter matching for Model Context Protocol (MCP) tool calls" ([v0.2.0](https://github.com/kubernetes-sigs/kube-agentic-networking/releases/tag/v0.2.0)).
- On 2026-12-09, `main` added `v1alpha2` types that are not served (commit `e84ffae`, PR #363).
- The only conformant implementation is the Envoy-based reference controller in the same repo ([implementations](https://github.com/kubernetes-sigs/kube-agentic-networking/blob/main/site-src/implementations.md)).
- The API has no field for prompt or content checks. An issue search for "guardrail", "payload" and "prompt" found no guardrail proposal. The PR "Add MCPGatewayExtension proposal" ([#294](https://github.com/kubernetes-sigs/kube-agentic-networking/pull/294)) is open [src].

Answer for item 3: an experimental API exists for MCP authorization (which agent can call which tool, with which parameters). It does not inspect content. Envoy AI Gateway is not a listed implementation.

## 4. Envoy AI Gateway (Agent Router)

### Extension points in v1.3.0 on Envoy Gateway v1.10.0

- `EnvoyExtensionPolicy` has `wasm`, `extProc`, `lua` and also `dynamicModule` ([`envoyextensionypolicy_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/envoyextensionypolicy_types.go)) [src]. A dynamic module must be registered in `EnvoyProxy.spec.dynamicModules` as a local `.so` path or a remote URL with a SHA256 ([`dynamic_module_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/dynamic_module_types.go)) [src].
- The default proxy image of Envoy Gateway v1.10.0 is Envoy `v1.40.2` (`shared_types.go`) [src].
- `SecurityPolicy.extAuth` (HTTP or gRPC) is in the earlier note. An ext_authz server sees the request body only when the policy sends it [unverified].
- `MCPRoute.securityPolicy.authorization` has rules with a JWT `source`, a `target` of `tools` (backend and tool name), `cel` and `action`. The CEL attributes include `request.mcp.method`, `request.mcp.tool` and `request.mcp.params`. The comment says: "The CEL expression support is experimental" ([`mcp_route.go`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/api/v1alpha1/mcp_route.go)) [src].

### Filter order with Agent Router

From the Built On Envoy `switchyard` [README](https://github.com/tetratelabs/built-on-envoy/blob/main/extensions/switchyard/README.md#using-with-agent-router) [src]. Agent Router source was not checked for these claims [unverified]:

- "Agent Router inserts its ext_proc filter before the first `lua`, `ext_proc` or `wasm` filter of the listener. Envoy Gateway places dynamic modules after those".
- "The policy must target the whole Gateway." For Agent Router routes, the first matched route is usually the catch-all `route-not-found` rule. A policy on specific routes misses it.
- So a guardrail filter that must run before Agent Router needs the `EnvoyProxy` `filterOrder` setting.

### Roadmap issues and PRs

- Issue [#1409](https://github.com/theagentrouter/agent-router/issues/1409) "Prompt Gaurd/Moderation": open since 2025-10-22. It says users can use ExtProc or ext_authz in the meantime [src].
- PR [#2696](https://github.com/theagentrouter/agent-router/pull/2696) "feat: add configurable request and response guardrails": open, not merged, last update 2026-11-30, mergeable state `behind` [src]:
  - A `GuardrailPolicy` CRD in `v1alpha1` and `v1beta1`. The guard runs in the Agent Router ExtProc.
  - Providers: in-process regex, Presidio, AWS Bedrock `ApplyGuardrail`, Azure AI Content Safety, and a custom HTTP provider (comment of 2026-09-28).
  - Actions: block, monitor, mask. A violation returns HTTP `403`. Response guards buffer a streamed response until the check is complete.
  - The design is `docs/proposals/013-guardrails/proposal.md` in the PR branch. Its `targetRefs` refer to `AIServiceBackend` resources only. It does not mention InferencePool or MCP.
- PR [#3066](https://github.com/theagentrouter/agent-router/pull/3066) "docs: propose MCPBackendExtensionPolicy CRD": open, created on 2026-11-22. The CRD attaches Envoy Gateway dynamic modules to the requests from the MCP proxy to each MCPRoute backend, "e.g., token exchange, guardrails" [src].
- Issue [#2920](https://github.com/theagentrouter/agent-router/issues/2920) "mcp: support per-backend authorization rules in MCPRoute" (open, 2026-10-25). Issue [#1919](https://github.com/theagentrouter/agent-router/issues/1919) "Adding support for external security provider integration" (open, 2026-03-04) [src].

### Built On Envoy guardrail filters

From [`tetratelabs/built-on-envoy`](https://github.com/tetratelabs/built-on-envoy) (Apache-2.0, latest release v0.7.0 on 2026-10-14) [src]:

- The `composer` extension is an Envoy dynamic module (`libcomposer.so`) with all in-tree Go extensions. `minEnvoyVersion: 1.39.0`.
- `bedrock-guardrails`: checks the user prompt of an OpenAI chat completion request against Bedrock Guardrails. Actions: mask, block or none. It authenticates with a Bedrock API key. Each guardrail is one HTTP call to Bedrock.
- `azure-content-safety`: Prompt Shield on the request, text analysis on the response. Block (`403`) or monitor mode, and `fail_open`. It reads OpenAI Chat Completions, OpenAI Responses and Anthropic Messages.
- A `waf` extension is also in the tree. Its content was not read [unverified].
- An Agent Router maintainer pointed to these two extensions in the review of PR #2696 [src].

Answer for item 4: Agent Router v1.3.0 has no guardrail API. Today you add a guard with Envoy Gateway `EnvoyExtensionPolicy` (ExtProc, Wasm or a dynamic module) or `SecurityPolicy.extAuth`. A native `GuardrailPolicy` is an open PR.

## 5. Guardrail servers for Envoy

| Server | Envoy ExtProc gRPC | Version and date | What it is | Source |
|---|---|---|---|---|
| vLLM Semantic Router | Yes, native. `server.go` calls `ext_proc.RegisterExternalProcessorServer`. | v0.5.0, 2026-12-02 | A router with a jailbreak check on the input and a response guard | [`pkg/extproc`](https://github.com/vllm-project/semantic-router/tree/v0.5.0/src/semantic-router/pkg/extproc) [src] |
| llm-d IPP | Yes, native | v1.1.0, 2026-12-03 | A plugin framework. You write the guardrail plugin in Go. | see section 2 [src] |
| NVIDIA NeMo Guardrails | No. HTTP only. | v0.25.0, 2026-11-19 | `POST /v1/checks` gives a verdict. `POST /v1/chat/completions` runs the rails around an LLM. A "gateway server" mode keeps the provider formats. | [`server/api.py`](https://github.com/NVIDIA-NeMo/Guardrails/blob/v0.25.0/nemoguardrails/server/api.py), [README](https://github.com/NVIDIA-NeMo/Guardrails/blob/v0.25.0/README.md) [src] |
| Protect AI LLM Guard | No. HTTP only. | Archived | The README says: "THIS PROJECT HAS BEEN ARCHIVED". The API has `/analyze/prompt` and `/scan/output`. | [README](https://github.com/protectai/llm-guard/blob/main/README.md), [`app.py`](https://github.com/protectai/llm-guard/blob/main/llm_guard_api/app/app.py) [src] |
| Meta Llama Guard | No. It is a model. | README lists Llama Guard 1 to 3 and Prompt Guard | Serve it with vLLM. An adapter must build the prompt and read the verdict. | [PurpleLlama README](https://github.com/meta-llama/PurpleLlama/blob/main/README.md) [src] |
| FMS Guardrails Orchestrator | No. HTTP API. | 0.18.3 (`Cargo.toml` on `main`) | Calls detector servers on the input and output | [README](https://github.com/foundation-model-stack/fms-guardrails-orchestrator/blob/main/README.md) [src] |
| Built On Envoy filters | Not ExtProc. Envoy dynamic modules in the proxy. | v0.7.0, 2026-10-14 | Bedrock Guardrails, Azure Content Safety | see section 4 [src] |

- The NeMo Guardrails README measured 11 to 17 ms p50 latency added by the server with IORails, at concurrency 1 to 128. The test used mock LLMs on an Apple M4 [src].
- The Semantic Router guide for Agent Router pins Agent Router v1.0.0 and Envoy Gateway v1.8.1 ([`ai-gateway.md`](https://github.com/vllm-project/semantic-router/blob/v0.5.0/website/docs/installation/k8s/ai-gateway.md)) [src]. Whether it works with v1.3.0 is [unverified]. Whether Semantic Router blocks on PII is [unverified].
- `PromptCultivator/guardrail-bench` says it has a "sub-millisecond Go Envoy ext_proc filter" for guardrails. It has 0 stars and was created on 2026-11-19. Its code was not read [unverified].
- A server with an HTTP API only (NeMo, LLM Guard, Llama Guard, FMS) needs an adapter. The adapter is a small ExtProc or ext_authz server. It sends the prompt text to the HTTP API and returns allow or deny.

## For this lab

What you can use today with Envoy AI Gateway v1.3.0 on Envoy Gateway v1.10.0:

- MCP tool control: `MCPRoute` `toolSelector` and `securityPolicy.authorization` with tool targets and CEL on `request.mcp.params` [src]. This covers tool-level allow and deny. It does not check content.
- Prompt and response guards: an `EnvoyExtensionPolicy` that targets the whole Gateway, with one of these:
  - `extProc` to vLLM Semantic Router (native ExtProc, jailbreak check), or to llm-d IPP with your own plugin.
  - `extProc` or `SecurityPolicy.extAuth` to an adapter in front of NeMo Guardrails `/v1/checks` or a Llama Guard model on vLLM.
  - `dynamicModule` with the Built On Envoy `bedrock-guardrails` filter, if the lab can call Bedrock.
- Test the filter order in the lab: where the guard runs relative to the Agent Router ExtProc, and the latency on long prompts [unverified].
- The agentgateway prompt guards (regex, OpenAI moderation, Bedrock Guardrails, Google Model Armor, webhooks) have no one-to-one replacement in Agent Router v1.3.0.

What to wait for:

- Agent Router PR #2696 (`GuardrailPolicy`). Check that it can target an InferencePool rule before you plan on it.
- Agent Router PR #3066 (`MCPBackendExtensionPolicy`) for guards on MCP backend calls.
- Gateway API: a GEP for body processing and a GEP for external callouts. Neither exists yet. Use of GEP-5224 listener filters needs Envoy Gateway support [unverified].
- kube-agentic-networking `v1alpha2`, if Envoy Gateway or Agent Router implements `XAccessPolicy` [unverified].
