---
status: accepted
---

# A Coraza WAF server behind agentgateway

The front door needs WAF controls: the OWASP Core Rule Set, IP rules and custom rules. It must keep one L7 hop and the GitOps model, and it must not need a license.

## Decision

- The WAF is OWASP Coraza v3 with the OWASP Core Rule Set v4 (`coraza-coreruleset`). Both are maintained open-source projects.
- You write only the adapter, `waf-server`: a small Go service that implements the Envoy ExtProc gRPC API and calls Coraza. Coraza has no ExtProc connector, and agentgateway cannot load Wasm filters.
- An `AgentgatewayPolicy` attaches it with `traffic.extProc`. agentgateway sends each request to it, and it returns allow or block. It is a check call, not a second proxy.
- Processing options:
  - Request headers: `Send`.
  - Request body: `BufferedPartial`. A long prompt sends only its first part.
  - Response body: `None`, so the token stream is not delayed.
  - `requestAttributes` sends the client IP with the CEL expression `string(source.address)`.
  - `failureMode: FailClosed`.
- The rules (CRS settings, exclusions for prompts, IP rules) are in a ConfigMap that Flux applies.
- The NLB keeps the client IP with the target group attribute `preserve_client_ip.enabled=true`. For TCP targets of type IP, the default is off.
- The code is in `waf-server/`. Its image goes to a third ECR repository.
- Phase 8 builds it. It starts in detection mode (`SecRuleEngine DetectionOnly`), then changes to blocking after the false positives are fixed.

## Considered options

- **Solo Enterprise for agentgateway with `WAFPolicy`.** Built in and supported, but it needs a license.
- **AWS WAF on an ALB or CloudFront.** A second L7 hop and an AWS-only edge. The AWS core rule set blocks bodies over 8 KB.
- **An open-source Coraza ExtProc server.** The only one found has 0 stars.
- **An Envoy-based gateway (for example Envoy Gateway or Istio) with `coraza-proxy-wasm`.** No custom code, but it replaces agentgateway and its LLM features.
- **No WAF.** The IP allowlist, the API key and the token limits cover one user, but not the WAF controls.

## Consequences

- You own the adapter and the rule tuning: the CRS updates, the tests and the false positives. Coraza and the CRS stay upstream code.
- Each request adds one gRPC call. Rung 8 (gateway overhead) measures it.
- The WAF inspects only the first part of a long prompt. Prompt content stays the job of the agentgateway prompt guards.
- The facts and sources are in [`agentgateway-security-policies.md`](../../../../docs/research/agentgateway-security-policies.md).
