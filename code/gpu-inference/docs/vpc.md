# The VPC of the GPU inference lab

## The idea

- The nodes and pods must not be reachable from the internet. So they live in private subnets with no public IP.
- The nodes still need the internet: Hugging Face for the weights, GHCR for the Flux artifact. One NAT gateway gives them a way out, not a way in.
- Most bytes go to S3 (the weights and the ECR image layers). A free S3 gateway endpoint carries that traffic, so it does not pay the NAT charge for each GB.
- GPU spot capacity changes between AZs. Subnets in 3 AZs give Karpenter more places to find a g6e.
- Your laptop does not enter the VPC until Phase 8. `kubectl port-forward` goes through the EKS API.

## The picture

![VPC of the GPU inference lab](diagrams/vpc.svg)

## The cast

In the VPC (`10.0.0.0/16`, us-east-1):

- **Internet gateway**: connects the public subnets to the internet.
- **Public subnets** (`/24`, one for each AZ): hold only the NAT gateway and, from Phase 8, the NLB.
- **NAT gateway** (AZ a only): lets the private subnets start connections to the internet. Nothing can start a connection back in.
- **Private subnets** (`/19`, one for each AZ): hold all nodes. The VPC CNI gives each pod an IP from this range.
- **System node** (t4g.medium): runs Flux, ACK, Karpenter and the gateway.
- **GPU nodes** (g6e): Karpenter starts them on spot in any of the 3 private subnets.
- **Route tables**: one for the public subnets, one for the private subnets.
- **S3 gateway endpoint**: a route table entry that sends S3 traffic to S3 inside the AWS network.
- **Security groups**: the node group allows no inbound traffic from the internet. From Phase 8, the NLB group allows only your IP.

In the region, outside the VPC:

- **EKS control plane**: AWS runs it. It has a public endpoint for `kubectl`.
- **S3 bucket**: model weights and the Terraform state of the daily stack.
- **ECR**: the vLLM image and the model image. ECR keeps the image layers in S3, so layer pulls also use the S3 endpoint.

## The flow in phases

### Once each day: Terraform creates the network

```mermaid
flowchart LR
  vpc[VPC 10.0.0.0/16] --> pub[3 public /24 + internet gateway]
  pub --> nat[NAT gateway in AZ a]
  vpc --> priv[3 private /19]
  nat --> rt[private route table]
  priv --> rt
  rt --> ep[S3 gateway endpoint]
```

Terraform creates the VPC, then the subnets, the internet gateway and the NAT gateway. The private route table gets two routes: `0.0.0.0/0` to the NAT gateway, and the S3 prefix list to the endpoint. The subnet tags let Karpenter and the AWS Load Balancer Controller find the subnets.

### Each request from a pod

```mermaid
sequenceDiagram
  participant Pod as Pod (private subnet)
  participant RT as Private route table
  participant EP as S3 endpoint
  participant NAT as NAT gateway
  participant Net as Internet
  Pod->>RT: connect to S3 (weights, ECR layers)
  RT->>EP: S3 prefix list matches
  Pod->>RT: connect to huggingface.co
  RT->>NAT: 0.0.0.0/0 matches
  NAT->>Net: source IP of the NAT
```

The route table selects the most specific route. An S3 address matches the prefix list of the endpoint, so S3 traffic never reaches the NAT gateway. All other outbound traffic leaves through the NAT gateway with its public IP.

### Your laptop and the cluster

```mermaid
sequenceDiagram
  participant You as Your laptop
  participant API as EKS API (public)
  participant NLB as NLB (Phase 8)
  participant GW as Envoy pod (Envoy AI Gateway)
  You->>API: kubectl port-forward (IAM auth)
  API->>GW: stream to the pod
  You->>NLB: HTTPS, only your IP
  NLB->>GW: TCP (L4)
```

Until Phase 8, the only way in is the EKS API, which checks your IAM identity. In Phase 8, the NLB gives a second way in. Its security group allows only your IP, and the gateway checks an API key.

## Lifetimes

- **VPC, subnets, NAT gateway, endpoint**: one session. `just down` deletes them.
- **NAT gateway public IP**: one session. It changes each day.
- **S3 bucket and ECR**: the whole project. They are in the persistent stack.

## Why the design looks like this

- **Private subnets for nodes**: a GPU node with a public IP is one wrong security group rule from the internet.
- **One NAT, not three**: one NAT is the cheapest way out. It costs $0.045 for each hour and $0.045 for each GB. The AWS page shows this rate for Ohio, and the us-east-1 rate is not checked. If AZ a fails, the lab stops, which is acceptable for a lab.
- **S3 gateway endpoint**: it is free, and it stops the NAT charge for the largest downloads. The weights alone are 30.9 GB: about $1.39 each time through the NAT.
- **No interface endpoints**: each one costs about $0.01 for each AZ for each hour (not checked for us-east-1), plus $0.01 for each GB. Five endpoints in 3 AZs cost about $0.15 for each hour, more than one NAT gateway.
- **`/19` private subnets**: the VPC CNI uses one VPC IP for each pod. A `/19` has 8,190 addresses, much more than this lab needs.
- **3 AZs**: EKS needs 2 or more. A third AZ adds spot capacity pools for g6e.

## The names

- **AZ**: an availability zone, one data center group in the region.
- **CIDR**: an IP range, written as address/prefix. `/16` has 65,536 addresses, `/19` has 8,192, `/24` has 256. AWS keeps 5 of each subnet.
- **Prefix list**: a named set of CIDRs. AWS keeps one for S3 in each region.
- **Gateway endpoint**: a VPC endpoint that works as a route table entry. Only S3 and DynamoDB have one. It is free.
- **Interface endpoint**: a VPC endpoint that is a network interface in your subnet. It has an hourly cost.

## Where each part is in the repo

- The VPC Terraform: `infra/cluster/` (Phase 2).
- The decision: [ADR 0004](adr/0004-private-vpc-one-nat-and-an-nlb-in-front-of-the-gateway.md).
- The diagram source: [`diagrams/vpc.drawio`](diagrams/vpc.drawio).

## What comes next

Read [the concepts doc](concepts.md) for the path of one request through the gateway to the GPU.
