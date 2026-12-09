# agentgateway v1.8.1: security policies at L7, and the Service of a Gateway

Question: Can agentgateway do the L7 protection of the GPU inference lab (`code/gpu-inference/`) behind a plain L4 load balancer, with no WAF, ALB or CloudFront?

Research date: 2026-12-09.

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
