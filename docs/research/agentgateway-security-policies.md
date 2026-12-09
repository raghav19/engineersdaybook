# agentgateway v1.8.1: security policies at L7, and the Service of a Gateway

Question: Can agentgateway do the L7 protection of the GPU inference lab (`code/gpu-inference/`) behind a plain L4 load balancer, with no WAF, ALB or CloudFront?

Research date: 2026-12-09.

Related: [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): Envoy AI Gateway, the other gateway with a Coraza Wasm filter.
Related: [aws-edge-protection-nlb](aws-edge-protection-nlb.md): the AWS side (Shield Standard, where WAF attaches).

Evidence tags: [doc] a page that was opened. [src] a source file at tag `v1.8.1` that was read. [unverified] no primary source was opened.

## Features

- The README lists auth (JWT, API keys, OAuth), "fine-grained RBAC with CEL policy engine", rate limiting, TLS and OpenTelemetry. It lists guardrails: "regex, OpenAI moderation, AWS Bedrock Guardrails, Google Model Armor, and custom webhooks" ([README](https://github.com/agentgateway/agentgateway/blob/v1.8.1/README.md)) [doc].
- Inference routing to self-hosted models uses the Kubernetes Inference Gateway extensions [doc].

## The AgentgatewayPolicy API

From `controller/api/v1alpha1/agentgateway/agentgateway_policy_types.go` [src]:

- A policy has the sections `frontend`, `traffic` and `backend`. The `frontend` section can target only a Gateway.
- `traffic` has `jwtAuthentication`, `basicAuthentication`, `apiKeyAuthentication`, `extAuth`, `authorization`, `rateLimit`, `cors`, `csrf`, `timeouts` and `retry`.
- A local rate limit sets `requests` or `tokens` for each `Seconds`, `Minutes` or `Hours`, with a `burst`. A request over the limit gets a `429`.
- Token limits count input and output tokens. The count is known only at the end of a request, so a token limit applies to the next requests.
- A global rate limit descriptor has the unit `Requests` or `Tokens`. A CEL expression selects the bucket, for example `jwt.sub` for each user.
- `frontend` has `tcp` (`maxConnections`, keepalive), `tls` (minimum and maximum TLS version), `http`, `proxyProtocol` and `networkAuthorization`.
- The file has the types `PromptGuardPolicy`, `BedrockGuardrailsPolicy` and `GoogleModelArmorPolicy`. Whether prompt guards apply to an InferencePool backend is [unverified].

## The Service of a Gateway

- The controller generates a Deployment and a Service for each Gateway. `AgentgatewayParameters` has a `service` overlay. Its `metadata` merges labels and annotations, and its `spec` is merged into the generated `ServiceSpec` with a strategic merge patch (`agentgateway_parameters_types.go`, `overlay_types.go`) [src].
- That the AWS Load Balancer Controller turns `spec.loadBalancerSourceRanges` into NLB security group rules is [unverified].

## Cloud deployment guidance in the agentgateway docs

Searched on 2026-12-09: the 422 pages of `agentgateway.dev` under `/docs/kubernetes/latest/` and `/blog/`. www.solo.io and docs.solo.io did not open from the sandbox.

- A Gateway gets a Service of type `LoadBalancer` (`agentgateway-proxy`). The setup guide checks its external IP ([gateway setup](https://agentgateway.dev/docs/kubernetes/latest/documentation/setup/gateway/)) [doc].
- The section "AWS EKS load balancer annotations" uses the `service` overlay of `AgentgatewayParameters`. It sets `service.beta.kubernetes.io/aws-load-balancer-type: "nlb"`, `aws-load-balancer-internal: "true"` for no public IP, cross-zone load balancing, and the subnets ([custom configs](https://agentgateway.dev/docs/kubernetes/latest/documentation/setup/customize/configs/)) [doc]. The NLB sends traffic directly to agentgateway. No ALB is in the example.
- v1.2.0 added "PROXY protocol v1/v2 (strict or optional)" ([release blog](https://agentgateway.dev/blog/2026-05-11-agentgateway-v1.2.0/)) [doc]. With it, agentgateway can see the client IP behind an L4 load balancer.
- No page mentions WAF, DDoS or an L7 load balancer in front of agentgateway [doc].

## Solo.io: reference architecture and Solo Enterprise for agentgateway

Read on 2026-12-09, Solo Enterprise for agentgateway docs version 2026.12.0.

- The only Solo.io reference architecture page is about agents built with kagent and ADK. It does not show the edge of a cluster ([BYO ADK kagent](https://www.solo.io/reference-architecture/byo-adk-kagent)) [doc].
- The network architecture shows clients that connect directly to the agentgateway proxy on the listener port, over a "public or cluster network". The diagram has no WAF or L7 load balancer in front ([network architecture](https://docs.solo.io/agentgateway/kubernetes/latest/documentation/about/architecture/network/)) [doc].
- Solo Enterprise has "a built-in Web Application Firewall (WAF) that is powered by the open source Coraza rule engine" ([about WAF](https://docs.solo.io/agentgateway/kubernetes/latest/documentation/security/waf/overview/)) [doc]:
  - A `WAFPolicy` resource holds the rules. An `EnterpriseAgentgatewayPolicy` attaches it to a route or a Gateway.
  - Options: the OWASP Core Rule Set v4, IP filtering, and custom Coraza SecLang rules.
  - The controller starts one shared `waf-server` for each GatewayClass. The proxy sends the request to it over the ExtProc API (gRPC, port 8084), and the server returns allow or block. The WAF checks request headers, request body, response headers and response body, in 4 phases.
- IP filtering uses `REMOTE_ADDR`, the peer IP of the connection. Behind a cloud load balancer, this is the address of the load balancer, not the client. The proxy does not use `X-Forwarded-For` for it ([IP filtering](https://docs.solo.io/agentgateway/kubernetes/latest/documentation/security/waf/ip-filtering/)) [doc].
- The install needs a Solo Enterprise license key. The docs say to contact an account representative to get one ([Helm install](https://docs.solo.io/agentgateway/kubernetes/latest/documentation/install/helm/)) [doc].
- The open-source API has an `extProc` field. A GitHub search for a Coraza ExtProc server found one repository, `UtterSecure/envoy-extproc-waf`, with 0 stars [src]. Whether it works with agentgateway is [unverified].

## The Coraza connectors

Read on 2026-12-09 from the `corazawaf` GitHub organization [src]:

- OWASP Coraza is the WAF engine, a Go library (4,099 stars). `coraza-coreruleset` packages the OWASP Core Rule Set for it.
- The maintained connectors: `coraza-caddy` (Caddy), `coraza-proxy-wasm` (a proxy-wasm filter for Envoy), `coraza-spoa` (HAProxy). `coraza-nginx` and `coraza-apache` are experimental. The `corazawaf/charts` repo has Helm charts for `coraza-caddy` and `coraza-spoa` only.
- No connector implements the Envoy ExtProc API.
- The agentgateway v1.8.1 policy API has no Wasm field. So agentgateway cannot load `coraza-proxy-wasm`.

## Community Coraza ExtProc servers

A GitHub search on 2026-12-09 found these projects. None of them is in the `corazawaf` organization [src]:

| Repo | Stars | Note |
|---|---|---|
| `inkwall-dev/inkwall` | 10 | A Kubernetes WAF operator with Coraza and the CRS. It was created on 2026-09-30. |
| `rikatz/coraza-envoy-extproc` | 3 | Its description says "an Envoy ext_authz filter". |
| `davideshay/coraza-extproc` | 3 | No description. |
| `UtterSecure/envoy-extproc-waf` | 0 | An ext_proc sidecar with Coraza and the CRS. |

Not checked: whether each one works with the agentgateway `traffic.extProc` policy, and its release history [unverified].
