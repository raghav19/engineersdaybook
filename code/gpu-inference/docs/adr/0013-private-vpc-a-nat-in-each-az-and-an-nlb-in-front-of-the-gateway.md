---
status: accepted
---

# Private VPC with a NAT gateway in each AZ, and an NLB in front of the gateway

The nodes must not be reachable from the internet. Large downloads (weights, images) must not pay NAT charges. The demo client must reach the gateway from a laptop.

## Decision

- One VPC in 3 AZs. Private /19 subnets for all nodes and pods. Public /24 subnets for the NAT gateways and the NLB.
- One zonal NAT gateway in each public subnet. Each AZ has its own private route table. Its `0.0.0.0/0` route goes to the NAT gateway of the same AZ. Its S3 prefix list goes to the S3 gateway endpoint.
- One public route table for the 3 public subnets: `0.0.0.0/0` goes to the internet gateway. The public subnets use no NAT.
- The EKS API endpoint is private only. The public endpoint is off. The nodes reach the API inside the VPC. `kubectl` and Terraform on your laptop reach it through Session Manager port forwarding on a t4g.nano access node in a private subnet ([`eks-private-endpoint-laptop-access.md`](../../../../docs/research/eks-private-endpoint-laptop-access.md)).
- One S3 gateway endpoint, on the 3 private route tables. S3 traffic (weights and ECR image layers) does not go through a NAT gateway.
- No interface endpoints.
- The gateway is Envoy AI Gateway ([ADR 0010](0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md)).
- From Day 3, before rung 1: NLB (L4) with a security group that allows only your IP, then the gateway (L7) with an API key. The load client on your laptop uses this path ([ADR 0012](0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)).
- The NLB listener is TCP, and its idle timeout is longer than the bring-up of a pod ([ADR 0011](0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)).
- No WAF in front of the gateway. The WAF is a filter in the gateway (ADR 0010).
- The gateway does all L7 security with policies in Git: TLS, the API key, token limits and the WAF.
- The Service of the gateway makes the NLB. A security group that Terraform makes allows only your IP ([ADR 0016](0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)). Shield Standard protects the NLB from L3 and L4 DDoS.

## Considered options

- **Public subnets, no NAT.** No network cost, but each node has a public IP.
- **Interface endpoints, no NAT.** Fully private, but costs more than a NAT gateway, and Hugging Face is not reachable.
- **One zonal NAT gateway in AZ a for all 3 private subnets.** This was the first decision. It has one hourly charge. But if AZ a fails, all private subnets lose the internet. Also, the nodes in AZ b and AZ c send their NAT traffic to another AZ. The owner selected the production pattern: each AZ has its own way out.
- **A regional NAT gateway.** It needs no public subnet and follows the workloads across AZs. Its price is not checked, and it can take up to 60 minutes to expand to a new AZ.
- **EKS public endpoint open to all.** IAM still checks each call, but the whole internet reaches the API.
- **EKS public endpoint for your IP only, private endpoint on.** This was the first decision. `kubectl` works with no tunnel. But the API is on the internet, and an IP change opens a gap until you update the allowlist. The owner selected private only: no user request needs the API, because all requests go through the NLB.
- **ALB with WAF in front of the gateway.** WAF cannot attach to an NLB. WAF reads at most 64 KB of a request body, so it cannot inspect a long prompt. It adds a second L7 hop.
- **CloudFront with WAF and an internal NLB.** No ALB and no public load balancer, but a second L7 hop and an AWS-only edge. CloudFront waits 30 seconds for the first byte by default, and a long prefill takes longer.

## Consequences

- Three NAT gateways: three hourly charges and three Elastic IPs each day. If one AZ fails, the other two AZs keep their internet access.
- Three private route tables, one for each AZ. Terraform must associate each private subnet with the route table of its AZ.
- If your IP changes, run `just up` again. It sets your IP in the NLB group.
- Each `kubectl` and each Terraform step that calls the Kubernetes API needs the Session Manager tunnel. The access node runs each day, and the cluster security group allows TCP 443 from it.
- The network detail is in [the network doc](../network.md).
- Prefix-aware routing stays in the gateway, because only an L7 proxy can read the prompt.
