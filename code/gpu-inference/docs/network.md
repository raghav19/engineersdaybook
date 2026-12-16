# The network of the GPU inference lab

Status: final for review. The decisions are in [ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md) and [ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md).

## The idea

- The nodes and pods must not be reachable from the internet. So they are in private subnets and have no public IP.
- The nodes still need the internet: Hugging Face for the weights, GHCR for the Flux artifact, the AWS APIs. A NAT gateway in each AZ is their way out, not a way in. Each private subnet uses the NAT gateway of its own AZ.
- Most bytes go to S3 (the weights and the ECR image layers). A free S3 gateway endpoint carries this traffic, so it does not pay the NAT charge for each GB.
- Your laptop has two ways in. The NLB accepts only your IP, for the model API. The EKS API is private, and `kubectl` reaches it through a Session Manager tunnel.
- The load test runs on your laptop and goes through the NLB, the same path as a user. So each TTFT includes the internet round trip. When a pool scales from zero, each hop must keep the connection open for the full bring-up.

## The picture

![The network of the GPU inference lab](diagrams/vpc.svg)

## The cast

On your laptop:

- **Load client**: sends the test prompts through the NLB and measures TTFT and TTFO ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)).
- **OpenCode**: the coding agent. It uses the same path as the load client.
- **`kubectl`**: talks to the private EKS endpoint through the Session Manager tunnel on the access node. It also carries the port-forwards to Grafana and Prometheus.

In the VPC (`10.0.0.0/16`, us-east-1):

- **Internet gateway**: connects the public subnets to the internet.
- **Public subnets** (`/24`, one for each AZ): hold the NAT gateways and the NLB. Their route table sends `0.0.0.0/0` to the internet gateway. They do not use a NAT gateway.
- **NAT gateways** (zonal, one in each public subnet): the way out for the private subnet of the same AZ. Nothing can start a connection back in.
- **Private subnets** (`/19`, one for each AZ): hold all nodes. The VPC CNI gives each pod an IP from this range. EKS puts the network interfaces of the private API endpoint here.
- **Access node**: a t4g.nano in a private subnet, with SSM and no inbound rule. It carries the Session Manager tunnel from your laptop to the EKS API.
- **System node** (t4g.large, on-demand): runs Flux, ACK, Karpenter, KEDA, the gateway, Prometheus and Grafana.
- **GPU nodes** (g6e, g6): Karpenter starts them on spot in any of the 3 private subnets.
- **Route tables**: one for the 3 public subnets, and one for each private subnet.
- **S3 gateway endpoint**: a route table entry that sends S3 traffic to S3 inside the AWS network.
- **Security groups**: the NLB group allows only your IP. The node group allows no traffic from the internet. It allows TCP 8000 from itself, so Envoy reaches vLLM on any node. The cluster group controls the private API endpoint.

In the region, outside the VPC:

- **EKS control plane**: the endpoint is private only. The nodes and the access node reach the API inside the VPC. The public endpoint is off.
- **S3 buckets**: the weights bucket of the region (`storage`) and the state bucket (`account`).
- **ECR**: the vLLM image, the model image and the WAF filter. ECR keeps the image layers in S3, so layer pulls also use the S3 endpoint.

## The paths and the rules

| Path | Rule |
|---|---|
| Laptop → EKS API, TCP 443 | A Session Manager tunnel (`AWS-StartPortForwardingSessionToRemoteHost`) through the access node to the private endpoint. IAM checks the session. The cluster security group allows TCP 443 from the access node. IAM and an EKS access entry check each API call. |
| Laptop → NLB, TCP 443 | The NLB security group allows your IP `/32`. Terraform makes the group at `just up` ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)). Envoy ends TLS, then checks the API key. |
| NLB → Envoy pod | Target type `ip`, client IP kept. The Load Balancer Controller adds the node group rule for the NLB group. |
| Envoy → endpoint picker, Envoy → vLLM pod | Inside the VPC. vLLM listens on port 8000. The node security group allows TCP 8000 from itself. All nodes have this group: the system node group, and each Karpenter GPU node through `securityGroupSelectorTerms` in the `EC2NodeClass`. |
| Nodes → EKS API | The private endpoint. The cluster security group allows the nodes. |
| Nodes → S3, ECR layers | The S3 gateway endpoint. |
| Nodes → Hugging Face, GHCR, AWS APIs | The NAT gateway of the same AZ. |

## The flow in phases

### Once each day: Terraform creates the network and the API endpoint

```mermaid
flowchart LR
  vpc[VPC 10.0.0.0/16] --> pub[3 public /24 + internet gateway]
  pub --> nat[a NAT gateway in each AZ]
  vpc --> priv[3 private /19]
  nat --> rt[a private route table in each AZ]
  priv --> rt
  rt --> ep[S3 gateway endpoint]
  priv --> eks[EKS: private endpoint only]
```

Terraform creates the VPC, then the subnets, the internet gateway and the 3 NAT gateways. Each private route table gets two routes: `0.0.0.0/0` to the NAT gateway of its AZ, and the S3 prefix list to the endpoint. Then Terraform creates EKS with `endpoint_private_access` on and `endpoint_public_access` off. The subnet tags let Karpenter and the Load Balancer Controller find the subnets.

### Each load test request

```mermaid
sequenceDiagram
  participant L as Load client (laptop)
  participant N as NLB (L4)
  participant E as Envoy AI Gateway (L7)
  participant P as Endpoint picker
  participant V as vLLM pod
  L->>N: HTTPS on a kept-open connection
  N->>E: TCP, client IP kept
  E->>E: TLS, API key, WAF filter
  E->>P: which pod?
  P-->>E: the pod with the prefix
  E->>V: request
  V-->>L: first token, streamed back (TTFT)
```

The load client starts its clock when it sends the request. So its TTFT holds the internet round trip, the Envoy filters, the pick, the queue and the prefill. The client keeps its connections open, so the TLS handshake is only in the first request. Each run first sends a 1-token prompt with `max_tokens: 1`. Its TTFT is the **network floor**, and the ladder shows it next to each row.

### A request while the pool is at zero

```mermaid
sequenceDiagram
  participant L as Load client
  participant E as Envoy
  participant P as Endpoint picker
  participant K as KEDA
  participant C as Karpenter
  participant V as vLLM pod
  L->>E: request (NLB connection stays open)
  E->>P: which pod?
  P->>P: no pod: hold the request in the queue
  P-->>K: queue size, through Prometheus
  K->>K: set replicas to 1
  C->>V: start a GPU node, pod starts
  V-->>P: pod ready
  P-->>E: the new pod
  E->>V: request
  V-->>L: first token (cold TTFT)
```

The connection is silent for the whole bring-up, which takes minutes. Each hop must wait longer than the bring-up. Set each one to the same budget. Start with 900 s, and set the final value from the bring-up that Day 5 measures:

- **Load client**: the read timeout.
- **NLB**: the TCP idle timeout is 350 s by default, and the range is 60 to 6000 s. Set the annotation `service.beta.kubernetes.io/aws-load-balancer-listener-attributes.TCP-443: tcp.idle_timeout.seconds=900`. Above 350 s, the connection tracking timeout of the target ENI must be the same or longer.
- **Envoy**: `timeouts.request` and `streamIdleTimeout` on the `AIGatewayRoute` rule. The default request timeout is 60 s.
- **Endpoint picker**: the flow control request TTL. The example value is 60 s.

### Your laptop and the cluster

```mermaid
sequenceDiagram
  participant You as Your laptop
  participant API as EKS API (public, your IP)
  participant G as Grafana pod
  participant Pr as Prometheus pod
  You->>API: kubectl (IAM sign-in)
  You->>API: port-forward to Grafana
  API->>G: stream
  You->>API: port-forward to Prometheus
  API->>Pr: load client pushes its TTFT and TTFO (remote write)
```

Grafana and Prometheus get no load balancer. The load client pushes its histograms to the remote-write receiver of Prometheus through a port-forward. This push is not on the measured path.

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

The route table selects the most specific route. An S3 address matches the prefix list of the endpoint, so S3 traffic never reaches the NAT gateway. All other outbound traffic leaves through the NAT gateway of the same AZ, with the public IP of that NAT gateway.

## Lifetimes

- **VPC, subnets, NAT gateway, endpoint, EKS endpoints**: one day. `just down` deletes them.
- **NAT gateway public IPs** (3): one day. They change each day.
- **NLB and its DNS name**: from Day 3, one day. The load client reads the DNS name from the Service status each day.
- **Your IP in the NLB group**: until your IP changes. `just up` reads your current IP and passes it to Terraform. It is never in Git.
- **S3 buckets and ECR**: the whole project. They are in the kept components `account` and `storage`.

## Why the design looks like this

- **Private subnets for nodes**: a GPU node with a public IP is one wrong security group rule from the internet.
- **A NAT gateway in each AZ**: public subnets go to the internet gateway, so they need no NAT. With a NAT gateway in each AZ, the loss of one AZ does not cut the other AZs off from the internet, and no NAT traffic crosses AZs. It costs three hourly charges, not one. A regional NAT has no checked price, and it can take up to 60 minutes to expand to a new AZ ([`aws-vpc-eks-lab-facts.md`](../../../docs/research/aws-vpc-eks-lab-facts.md)).
- **S3 gateway endpoint**: it is free, and it stops the NAT charge for the largest downloads. The weights alone are 30.9 GB: about $1.39 each time through the NAT.
- **No interface endpoints**: each one costs about $0.01 for each AZ for each hour (not checked for us-east-1), plus $0.01 for each GB. Five endpoints in 3 AZs cost about $0.15 each hour, more than the 3 NAT gateways, and the nodes still need a NAT gateway for Hugging Face and GHCR.
- **EKS private endpoint only**: the internet cannot reach the API. No user request needs it, because all requests go through the NLB. `kubectl` uses a Session Manager tunnel through the access node: no VPN, no SSH and no open port ([`eks-private-endpoint-laptop-access.md`](../../../docs/research/eks-private-endpoint-laptop-access.md)). In the kubeconfig, `server` is `https://127.0.0.1:<local port>` and `tls-server-name` is the endpoint hostname. TODO: check that the certificate of the endpoint has the hostname, and that `kubectl exec`, `logs` and `port-forward` work through the tunnel.
- **The load test from your laptop**: it measures what a user feels. The internet round trip is in each number, so each run records the network floor ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)).
- **A TCP listener on the NLB, TLS in Envoy**: the WAF must read the request. Also, the idle timeout of a TLS listener is fixed at 350 s, which is too short for a scale from zero.
- **`/19` private subnets**: the VPC CNI uses one VPC IP for each pod. A `/19` has 8,190 usable addresses, much more than this lab needs.
- **3 AZs**: EKS needs 2 or more. A third AZ adds spot capacity pools for g6e.

The facts and their sources are in [`aws-vpc-eks-lab-facts.md`](../../../docs/research/aws-vpc-eks-lab-facts.md) and [`nlb-idle-timeout-and-eks-endpoint-access.md`](../../../docs/research/nlb-idle-timeout-and-eks-endpoint-access.md).

## The names

- **AZ**: an availability zone, one data center group in the region.
- **CIDR**: an IP range, written as address/prefix. `/16` has 65,536 addresses, `/19` has 8,192, `/24` has 256. AWS keeps 5 of each subnet.
- **Prefix list**: a named set of CIDRs. AWS keeps one for S3 in each region.
- **Gateway endpoint**: a VPC endpoint that works as a route table entry. Only S3 and DynamoDB have one. It is free.
- **Interface endpoint**: a VPC endpoint that is a network interface in your subnet. It has an hourly cost.
- **Idle timeout**: the time that a connection can carry no data before the NLB closes it.
- **Network floor**: the TTFT of a 1-token prompt. It is the part of TTFT that the network and the gateway add.

## Where each part is in the repo

- The VPC and EKS Terraform: modules in `modules/`, called by the roots `accounts/dev/envs/dev/<region>/network/` and `cluster/` (Phase 2 and 3).
- The NLB annotations and the route timeouts: `addons/envoy-ai-gateway` ([the front door](front-door.md)).
- The decisions: [ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md) and [ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md).
- The diagram source: [`diagrams/gpu-inference.drawio`](diagrams/gpu-inference.drawio), page `vpc`.

## What comes next

Read [the front door](front-door.md) for the NLB, the Envoy filters and the WAF rules.
