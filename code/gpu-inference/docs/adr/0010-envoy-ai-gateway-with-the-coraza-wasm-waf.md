---
status: accepted
---

# Envoy AI Gateway with the Coraza Wasm WAF

The gateway must send LLM requests to the InferencePool, and count and limit tokens. It must check an API key and run a WAF with the OWASP Core Rule Set. It must keep one L7 hop and the GitOps model. It must need no license and no custom code.

## Decision

- The gateway is Envoy AI Gateway v1.3.0 (now named Agent Router) on Envoy Gateway v1.10.0. It replaces agentgateway.
- Flux installs Envoy Gateway with the Helm values for InferencePool support (`extensionManager.backendResources`) and for token limits. Then Flux installs the AI Gateway chart.
- An `AIGatewayRoute` matches the header `x-ai-eg-model`. The gateway sets this header from the `model` field of the request. Each rule sends to one InferencePool, and the endpoint picker of the pool selects the pod (GIE v1.6.2).
- `llmRequestCosts` count the input and output tokens. A `BackendTrafficPolicy` uses these counts in a global rate limit. The global rate limit needs the rate limit service and Redis on the system node.
- A `SecurityPolicy` checks the API key. The keys and your IP come from outside Git ([ADR 0016](0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- An `EnvoyExtensionPolicy` loads the official `coraza-proxy-wasm` filter 0.6.0 into Envoy. Its `config` holds the Coraza directives and the OWASP Core Rule Set. The release is a zip file. CI checks its SHA-256 and pushes the `.wasm` file to ECR as an OCI image.
- The WAF starts in detection mode (`SecRuleEngine DetectionOnly`). It changes to blocking after the false positives on prompts are fixed.
- The `EnvoyProxy` resource sets the Service of Envoy: type LoadBalancer, the NLB annotations and the security group that Terraform makes. The NLB keeps the client IP (`preserve_client_ip.enabled=true`).
- The lab has no prompt guards in the gateway.

## Considered options

- **agentgateway with a Coraza ExtProc adapter.** We selected it first. It has prompt guards and token limits without Redis. But its WAF needs a Go service that we write and maintain.
- **agentgateway with a community Coraza ExtProc server.** No code, but the servers have 3 to 10 stars and are outside the Coraza organization.
- **Solo Enterprise for agentgateway.** It has a WAF and prompt guards, but it needs a license.
- **AWS WAF on an ALB or CloudFront.** A second L7 hop and an AWS-only edge. The AWS core rule set blocks bodies over 8 KB.

## Consequences

- No custom code in the request path. Coraza, the rule set and the gateway are upstream projects.
- The system node runs more pods: the Envoy Gateway controller, the AI Gateway controller, Envoy, the rate limit service and Redis. Day 4 checks the memory of the t4g.large.
- A token limit applies after the response. The request that goes over the limit completes, and the next request gets 429.
- `coraza-proxy-wasm` has had no release since July 2025. Its memory use and its latency on long prompts are not measured. Rung 8 (gateway overhead) measures the gateway with the filter and without it.
- Code in prompts can trigger the rule set. Detection mode shows the false positives before the WAF blocks.
- A later phase can add prompt guards through an ExtProc service.
- The settings of each policy and the traps to check on Day 3 are in [the front door](../front-door.md).
- The facts and sources are in [`envoy-ai-gateway-inference-and-waf.md`](../../../../docs/research/envoy-ai-gateway-inference-and-waf.md).
