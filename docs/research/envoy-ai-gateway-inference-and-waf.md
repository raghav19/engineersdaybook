# Envoy AI Gateway v1.3.0 (Agent Router): LLM routing, token limits and a Coraza WAF on Envoy Gateway

Question: Can Envoy AI Gateway replace agentgateway in the GPU inference lab (`code/gpu-inference/`)? Can it give a WAF with the OWASP Core Rule Set and no custom code?

Related: [agentgateway-security-policies](agentgateway-security-policies.md): the agentgateway policies and the Coraza connectors.
Related: [gpu-inference-stack](gpu-inference-stack.md): GIE v1.6.2, InferencePool and the endpoint picker.
Related: [llm-mcp-guardrails-upstream](llm-mcp-guardrails-upstream.md): the upstream guardrail work, the open `GuardrailPolicy` PR and guardrail servers. It adds `dynamicModule`, a fourth list of `EnvoyExtensionPolicy`.

Research date: 2026-12-09.

Evidence tags: [src] a source file or a release on GitHub that was opened. [unverified] no primary source was opened.

## Versions and name

- Envoy AI Gateway v1.3.0 was published on 2026-11-18. Envoy Gateway v1.10.0 was published on 2026-11-06 [src].
- The AI Gateway `go.mod` at v1.3.0 uses `github.com/envoyproxy/gateway v1.10.0` and `sigs.k8s.io/gateway-api-inference-extension v1.6.2` [src].
- The project now has the name "Agent Router", an Agentic AI Foundation project. The repo moved to `theagentrouter/agent-router`. The CRDs, the API group `aigateway.envoyproxy.io`, the images and the Helm charts keep their names ([README](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/README.md)) [src].
- The README shows a two-tier pattern. See the section "The two tiers".

## Install for InferencePool

From the v1.3.0 [InferencePool example](https://github.com/envoyproxy/ai-gateway/tree/v1.3.0/examples/inference-pool) and its setup page [src]:

- Install the GIE CRDs first. Then install Envoy Gateway with the base values of AI Gateway and the addon file `envoy-gateway-values-addon.yaml`.
- The addon sets `extensionManager.backendResources` to `InferencePool` in `inference.networking.k8s.io/v1`. It also sets the deploy type `GatewayNamespace`, which the GIE conformance test needs.
- The token rate limit has its own addon values file. You can give both addon files to one `helm upgrade`.
- The example `AIGatewayRoute` uses `aigateway.envoyproxy.io/v1beta1`.

## LLM routing

From [`ai_gateway_route.go`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/api/v1alpha1/ai_gateway_route.go) [src]:

- An `AIGatewayRoute` rule can match the header `x-ai-eg-model`. The gateway sets this header from the model of the request. Rules with this match appear in the OpenAI-compatible `/models` endpoint.
- `backendRefs` can point to an `InferencePool` (`inference.networking.k8s.io`). A rule can have only one InferencePool, and it cannot mix an InferencePool with an `AIServiceBackend`. The endpoint picker of the pool does the fallback.
- `llmRequestCosts` puts token counts in Envoy dynamic metadata under the namespace `io.envoy.ai_gateway`. The types are `InputToken`, `OutputToken`, `TotalToken`, `CachedInputToken`, `CacheCreationInputToken`, `ReasoningToken` and `CEL` ([`shared_types.go`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/api/v1alpha1/shared_types.go)).
- The v1.3.0 source tree has no file with the name guardrail, moderation or prompt guard.

## MCP

From [`mcp_route.go`](https://github.com/envoyproxy/ai-gateway/blob/v1.3.0/api/v1alpha1/mcp_route.go) [src]:

- An `MCPRoute` puts more than one MCP server behind one path. Each backend has a `toolSelector` with `include`, `includeRegex`, `exclude` and `excludeRegex`.
- The route security policy has `oauth` (issuer, audiences, JWKS, protected resource metadata), `apiKeyAuth`, `extAuth` and `authorization`.
- A backend can get an API key from a Secret, and the route can forward client headers to a backend.

## Guardrails

- A code search of `theagentrouter/agent-router` for "guardrail" finds no guardrail API. The hits are the Bedrock translator, release notes and blog posts [src].
- In the v1.3.0 release notes, a Bedrock `guardrail_intervened` stop now maps to `finish_reason: content_filter` ([v1.3.0](https://github.com/theagentrouter/agent-router/blob/main/release-notes/v1.3.0.md)) [src]. The guardrail runs in Bedrock, not in the gateway.
- The reference architecture blog uses "guardrails" for usage limits and central policy ([blog](https://github.com/theagentrouter/agent-router/blob/main/site/blog/2025/2025-07-15-envoy-ai-gateway-reference-architecture.md)) [src].

## The two tiers

From the same blog [src]:

- Tier one is the entry point. It routes to external providers (OpenAI, Anthropic, Bedrock, Vertex) or to the gateway of an internal model cluster. It has the auth and the global rate limits.
- Tier two is in the model-serving cluster. It routes and balances traffic to the self-hosted models.
- The blog does not say that a single cluster with only self-hosted models needs two tiers [src].

## Token limits

From Envoy Gateway v1.10.0 [`ratelimit_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/ratelimit_types.go) [src]:

- A `BackendTrafficPolicy` rate limit rule has `cost.request` and `cost.response`. A cost can come from a number or from dynamic metadata.
- `cost.response` works only for global rate limits. It reduces the counter after the response, so the limit applies to the next request.
- A global rate limit needs the rate limit service with a Redis backend (`RateLimitDatabaseBackend.redis` in [`envoygateway_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/envoygateway_types.go)).

## Security policy

From Envoy Gateway v1.10.0 [`securitypolicy_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/securitypolicy_types.go) and [`authorization_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/authorization_types.go) [src]:

- A `SecurityPolicy` has `apiKeyAuth`, `basicAuth`, `jwt`, `oidc`, `extAuth` and `authorization`.
- An authorization rule can match `clientCIDRs`, headers and JWT claims.

## Wasm and ExtProc

From Envoy Gateway v1.10.0 [`envoyextensionypolicy_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/envoyextensionypolicy_types.go), [`wasm_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/wasm_types.go) and [`ext_proc_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/ext_proc_types.go) [src]:

- An `EnvoyExtensionPolicy` has the lists `wasm`, `extProc` and `lua`.
- A Wasm code source is `http` or `image` (an OCI image). A Wasm entry has `config` (JSON) and `failOpen`.
- The ExtProc body modes are `Streamed`, `Buffered`, `BufferedPartial` and `FullDuplexStreamed`. `BufferedPartial` sends the body up to the buffer limit.

## coraza-proxy-wasm

- The latest release is 0.6.0, published on 2025-07-06. The release before it is 0.5.0, from 2024-01-04. The `main` branch had commits on 2026-12-07 [src].
- The README says that a WAF "requires a configuration and tuning" before production use. Its Envoy example has a Grafana dashboard for the memory use of the filter ([README](https://github.com/corazawaf/coraza-proxy-wasm/blob/main/README.md)) [src].
- The 0.6.0 release asset is a zip file, `coraza-proxy-wasm-0.6.0.zip`. It is not an OCI image. An Envoy Gateway Wasm source is `http` (with `url` and `sha256`) or `image` [src].
- The latency and the memory of the filter on long prompts were not measured [unverified].
