---
status: accepted
---

# Private VPC with one NAT, and an NLB in front of agentgateway

The nodes must not be reachable from the internet. Large downloads (weights, images) must not pay NAT charges. The demo client must reach the gateway from a laptop.

## Decision

- One VPC in 3 AZs. Private /19 subnets for all nodes and pods. Public /24 subnets for the NAT gateway and the NLB.
- One NAT gateway, in AZ a only.
- One S3 gateway endpoint. S3 traffic (weights and ECR image layers) does not go through the NAT.
- No interface endpoints.
- Until Phase 8, the client reaches agentgateway through `kubectl port-forward`.
- From Phase 8: NLB (L4) with a security group that allows only your IP, then agentgateway (L7) with an API key.
- No WAF in front of the gateway. The WAF is a check that agentgateway calls ([ADR 0009](0009-a-coraza-waf-server-behind-agentgateway.md)).
- agentgateway does all L7 security with `AgentgatewayPolicy`: TLS, API key or JWT, rate limits by requests and tokens, prompt guards.
- The Gateway's own Service makes the NLB. `loadBalancerSourceRanges` on that Service allows only your IP. Shield Standard protects the NLB from L3 and L4 DDoS.

## Considered options

- **Public subnets, no NAT.** No network cost, but each node has a public IP.
- **Interface endpoints, no NAT.** Fully private, but costs more than one NAT gateway, and Hugging Face is not reachable.
- **ALB with WAF in front of agentgateway.** WAF cannot attach to an NLB. WAF reads at most 64 KB of a request body, so it cannot inspect a long prompt. It adds a second L7 hop.
- **CloudFront with WAF and an internal NLB.** No ALB and no public load balancer, but a second L7 hop and an AWS-only edge. CloudFront waits 30 seconds for the first byte by default, and a long prefill takes longer.

## Consequences

- If AZ a fails, the private subnets lose internet access. That is acceptable for a lab.
- Prefix-aware routing stays in agentgateway, because only an L7 proxy can read the prompt.
