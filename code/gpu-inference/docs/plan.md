# The 5-day plan

Status: draft for review.

This plan builds the lab in 5 study days. Each day ends with a check. Day 1 has a VPC refresher, the build steps of the VPC, and the chain of the whole lab.

A **day** is one study day. A **phase** is one unit of work with its own branch and PR ([`CONTEXT.md`](../CONTEXT.md)). One day can cover parts of more than one phase.

## The idea

- Terraform builds only the parts that must exist before Flux can run: the persistent stack and the foundation.
- Flux applies all other parts from Git, through an OCI artifact that CI publishes.
- ACK makes AWS resources into Kubernetes objects. Flux applies them like any other manifest.
- Each layer needs the layer below it. `just up` builds from the bottom. `just down` deletes from the top.
- You write the Terraform and the manifests. The agent gives a brief and a check for each step. The agent sandbox has no AWS credentials, so you run all AWS commands on the host.

## The whole chain

```mermaid
flowchart TD
  p["Terraform, infra/persistent: S3 bucket, ECR, budget"] --> v["Terraform, infra/cluster: VPC"]
  v --> e["Terraform: EKS, system node, core add-ons, ACK controller roles, Flux"]
  e --> f["Flux: OCI artifact from GHCR"]
  f --> a["ACK: IAM roles, SQS, EventBridge, Pod Identity"]
  a --> k["Karpenter and NodePools: GPU nodes"]
  k --> w["vLLM, agentgateway, bench Job"]
```

Each box needs the box above it. The VPC needs the persistent stack because its Terraform state is in the S3 bucket. Flux needs the ACK controller roles, because ACK cannot create the roles of its own controllers.

Who creates what:

| Owner | Creates |
|---|---|
| Terraform, `infra/persistent` (once, local state) | The S3 bucket, the ECR repositories, the budget |
| Terraform, `infra/cluster` (each day, state in S3) | The VPC, EKS, the system node group, the core add-ons (vpc-cni, coredns, kube-proxy, eks-pod-identity-agent), the ACK controller roles, the Flux Operator and the FluxInstance |
| Flux (each day, from the OCI artifact) | The ACK controllers, the ACK resources, Karpenter, the NodePools, the NVIDIA device plugin, the AWS Load Balancer Controller, agentgateway, vLLM, the Jobs |
| ACK (each day, applied by Flux) | The Karpenter IAM role, the SQS queue, the EventBridge rules, the Pod Identity associations, the vLLM S3 role |

ACK does not own the S3 bucket. The bucket must live longer than the cluster ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)). On Day 2 the weights go into the bucket that Day 1 creates.

## The 5 days

| Day | Scope and check |
|---|---|
| 1 | Phase 2. The budget, the S3 bucket and ECR, then the VPC. Check: a private test instance gets to huggingface.co through the NAT gateway, and to S3 through the endpoint. |
| 2 | Phase 3, then the ACK part of Phase 4. EKS, the core add-ons, Flux, the CI job, the ACK controllers and the ACK roles. A Job copies the weights to S3. Check: Flux is ready, the ACK resources are synced, and the weights are in S3. |
| 3 | The rest of Phase 4, then Phase 5. Karpenter, the NodePools, the NVIDIA device plugin, a GPU test pod, then rungs 1 to 3. Check: the GPU pod runs `nvidia-smi`, and the bench Job writes the TTFT of rungs 1 to 3. |
| 4 | Phases 6 and 7. Rungs 4 to 8 and the time-slicing lab. Check: the TTFT of rungs 4 to 8. |
| 5 | Phases 8 to 11. The NLB and the API key, the bring-up tests, one 1M-context session, the write-up. Check: OpenCode works through the gateway, and the ladder chart has measured numbers. |

Day 5 has too much work for one day. See the open questions.

## Day 1: the VPC

### Refresher: the parts of a VPC

- **VPC**: a private IP range in one region. All parts below are in it.
- **Subnet**: one part of the VPC range, in one AZ. A subnet cannot cross AZs.
- **Route table**: a list of rules in the form "destination → target". Each subnet uses one route table. A subnet with no association uses the **main** route table.
- **Local route**: each route table has it. It keeps traffic to the VPC range inside the VPC. You cannot delete it.
- **Internet gateway (IGW)**: the door between the VPC and the internet. It maps each public IP to its private IP.
- **Public subnet**: a subnet whose route table sends `0.0.0.0/0` to the IGW. Only this route makes a subnet public.
- **Private subnet**: a subnet with no route to the IGW.
- **NAT gateway**: lets a private subnet start connections to the internet. Many private IPs leave with one public IP. Nothing outside can start a connection in.
- **Elastic IP (EIP)**: a fixed public IPv4 address. A public NAT gateway needs one.
- **Gateway endpoint**: a route table entry that sends S3 or DynamoDB traffic inside the AWS network. It is free and works only in its region.
- **Interface endpoint**: a network interface for one AWS service in your subnet. It has an hourly cost.
- **ENI**: an elastic network interface. Instances, NAT gateways, interface endpoints and load balancers each have one or more. With the VPC CNI, each pod takes one IP of an ENI.
- **Security group (SG)**: a stateful firewall on an ENI. It has allow rules only. A reply to an allowed connection gets in with no rule.
- **Network ACL (NACL)**: a stateless firewall on a subnet. It has allow and deny rules, which it checks in number order. You must also allow the reply.
- **Flow log**: a record of the accepted and rejected traffic of the ENIs.

### Refresher: CIDR math

- In `/n`, the first n bits are fixed. The range has 2^(32−n) addresses.
- `/16` has 65,536 addresses, `/19` has 8,192, `/24` has 256.
- AWS keeps 5 addresses in each subnet. In `10.0.0.0/24`: `.0` network, `.1` VPC router, `.2` Amazon DNS, `.3` future use, `.255` broadcast.
- A subnet starts at a multiple of its size. A `/19` starts where the third number is a multiple of 32: `10.0.0.0`, `10.0.32.0`, `10.0.64.0`.

The subnets of this lab:

| AZ | Private `/19` (nodes, pods) and public `/24` (NAT gateway, NLB from Day 5) |
|---|---|
| a | `10.0.0.0/19` and `10.0.96.0/24` |
| b | `10.0.32.0/19` and `10.0.97.0/24` |
| c | `10.0.64.0/19` and `10.0.98.0/24` |

`10.0.99.0` to `10.0.255.255` stays free.

### Refresher: how AWS selects the path of a packet

```mermaid
flowchart LR
  src["Pod in private-a"] --> sg{"SG allows out?"}
  sg -->|yes| nacl{"NACL allows out?"}
  nacl -->|yes| rt{"Route table: most specific match"}
  rt -->|"10.0.0.0/16, local"| vpc["Other IP in the VPC"]
  rt -->|"S3 prefix list"| ep["S3 gateway endpoint"]
  rt -->|"0.0.0.0/0"| nat["NAT in public-a, then IGW"]
```

The route table selects the most specific route that matches. An S3 address is in the S3 prefix list, which is more specific than `0.0.0.0/0`. Thus S3 traffic does not go through the NAT gateway. The NAT gateway is in a public subnet, and the route table of that subnet sends `0.0.0.0/0` to the IGW.

### Refresher: security groups and network ACLs

```mermaid
sequenceDiagram
  participant N as Node and its SG
  participant A as NACL of private-a
  participant H as huggingface.co
  N->>A: TCP to port 443. The SG checks its outbound rules.
  A->>H: The NACL checks its outbound rules.
  H-->>A: Reply to a high port
  A-->>N: The NACL checks its inbound rules again.
  Note over N: The SG lets the reply in with no rule.
```

The SG keeps the state of the connection, so the reply needs no rule. The NACL keeps no state, so it checks the reply as a new packet. This lab keeps the default NACL, which allows all traffic. The SGs do the filtering.

### Refresher: what EKS needs from the VPC

- Subnets in two or more AZs.
- DNS support and DNS hostnames on. Set them before the nodes join. A change after the join can make the nodes `NotReady`.
- One VPC IP for each pod (VPC CNI). That is why the private subnets are `/19`.
- Subnet tags:
  - Public subnets: `kubernetes.io/role/elb=1`. The AWS Load Balancer Controller puts an internet-facing NLB there.
  - Private subnets: `kubernetes.io/role/internal-elb=1`, and `karpenter.sh/discovery=<cluster-name>` so that Karpenter finds them.

### What changed since your last VPC

- **Regional NAT gateway.** A new mode that needs no public subnet. It follows the workloads across AZs. The older mode is now called zonal. ADR 0004 uses one zonal NAT gateway because of cost. The price of the regional mode is not checked.
- **S3 state locking.** The Terraform S3 backend locks with `use_lockfile = true` from Terraform 1.11. You do not need a DynamoDB table.

The facts and the sources are in the research note [`aws-vpc-eks-lab-facts.md`](../../../docs/research/aws-vpc-eks-lab-facts.md).

### The VPC chain: create order

```mermaid
flowchart TD
  vpc["aws_vpc"] --> sub["aws_subnet x 6"]
  vpc --> igw["aws_internet_gateway"]
  igw --> nat["aws_eip and aws_nat_gateway in public-a"]
  sub --> nat
  igw --> rtpub["Public route table and 3 associations"]
  nat --> rtpriv["Private route table and 3 associations"]
  rtpriv --> ep["aws_vpc_endpoint for S3"]
```

Terraform finds this order from the references between the resources. The NAT gateway does not refer to the IGW, but it cannot work without it. Add `depends_on = [aws_internet_gateway.this]` to the NAT gateway.

### The VPC chain: delete order

`terraform destroy` deletes in the reverse order. The delete fails when a resource that Terraform did not create still uses the VPC: an ENI, an SG, a load balancer or an instance. On Day 1 there are none. From Day 3, Karpenter nodes are such resources. From Day 5, the NLB is too. Thus `just down` follows this order ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)):

```mermaid
flowchart LR
  s["Suspend Flux"] --> d["Delete workloads and NodePools"]
  d --> k["Wait: no Karpenter node"]
  k --> a["Delete ACK resources and wait"]
  a --> t["terraform destroy"]
```

### Steps

Do each step, then do its check. Go to the next step only when the check passes.

0. **Prepare the host (once).**
   - Ask AWS for the vCPU quota (README, "Before Phase 2"). Do this first. The approval can take days, and Day 3 needs it.
   - Set up the AWS CLI profile. Install the Session Manager plugin for the AWS CLI.
   - Check: `aws sts get-caller-identity` shows your account.
1. **The persistent stack, `infra/persistent`, with local state.**
   - S3 bucket in us-east-1: versioning on, default encryption, all 4 Block Public Access settings on, object ownership "bucket owner enforced". Add a bucket policy that denies requests with `aws:SecureTransport` equal to `false`.
   - ECR repositories: the vLLM image and the model image.
   - Budget: $100, with email alerts at $50 and $80.
   - Why first: the NAT gateway costs money each hour, so the budget must exist before it. The state of `infra/cluster` goes into this bucket.
   - Check: `aws s3api get-public-access-block --bucket <bucket>` shows 4 × `true`. `aws budgets describe-budgets --account-id <id>` shows the budget.
2. **The backend and the VPC, `infra/cluster`.**
   - Backend: `backend "s3"` with `use_lockfile = true`. Use Terraform 1.11 or later.
   - `aws_vpc`: `10.0.0.0/16`, `enable_dns_support = true`, `enable_dns_hostnames = true`.
   - `aws_default_security_group` with no `ingress` and no `egress` blocks. Terraform then deletes all rules from the default SG. No resource can get open access through it.
   - Check: `aws ec2 describe-vpc-attribute --vpc-id <id> --attribute enableDnsHostnames` shows `true`. The default SG has empty `IpPermissions` and `IpPermissionsEgress`.
3. **The subnets.**
   - Find the AZs that have g6e. AZ names map to different zones in each account, so use the AZ IDs:
     `aws ec2 describe-instance-type-offerings --location-type availability-zone-id --filters Name=instance-type,Values=g6e.xlarge --region us-east-1`
   - Make 6 subnets with the CIDRs of the table above. Set `availability_zone_id`, not `availability_zone`.
   - Set `map_public_ip_on_launch = false` on all 6. No instance gets a public IP, also in a public subnet.
   - Add the tags of "What EKS needs from the VPC".
   - Check: `aws ec2 describe-subnets --filters Name=vpc-id,Values=<id> --query 'Subnets[].[CidrBlock,AvailabilityZoneId,MapPublicIpOnLaunch]'` shows 6 rows, all with `false`.
4. **The IGW and the public route table.**
   - `aws_internet_gateway`. A public route table with `0.0.0.0/0` to the IGW. Associate the 3 public subnets.
   - Check: `aws ec2 describe-route-tables` shows `0.0.0.0/0` to `igw-…` in the public route table.
5. **The NAT gateway and the private route table.**
   - `aws_eip` with `domain = "vpc"`. `aws_nat_gateway` in public-a, with `depends_on` the IGW.
   - A private route table with `0.0.0.0/0` to the NAT gateway. Associate the 3 private subnets.
   - Check: `aws ec2 describe-nat-gateways` shows the state `available`. The private route table shows `0.0.0.0/0` to `nat-…`.
6. **The S3 gateway endpoint.**
   - `aws_vpc_endpoint` with `service_name = "com.amazonaws.us-east-1.s3"`, `vpc_endpoint_type = "Gateway"` and the private route table.
   - Add no endpoint policy for now.
   - Check: the private route table has a route from `pl-…` to `vpce-…`.
7. **Flow logs (optional).**
   - `aws_flow_log` on the VPC, to the bucket with the prefix `flow-logs/`, traffic type `ALL`.
   - Add the statement for the log delivery service to the bucket policy in `infra/persistent`.
   - Check: after about 10 minutes, `aws s3 ls s3://<bucket>/flow-logs/ --recursive` shows objects.
8. **The proof: a test instance.** See the next section.
9. **Destroy.**
   - Delete `infra/cluster/test-instance.tf`. Run `terraform -chdir=infra/cluster apply` to delete the test instance.
   - Run `terraform -chdir=infra/cluster destroy`.
   - Check: `aws ec2 describe-nat-gateways --filter Name=state,Values=available` and `aws ec2 describe-addresses` are empty. The bucket, the ECR repositories and the budget are still there.

### The proof

Write the test instance in its own file, `infra/cluster/test-instance.tf`. You delete the file after the test.

- t4g.nano with Amazon Linux 2023 arm64, from the SSM parameter `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64`.
- In private-a. No key pair. An SG with no inbound rule and outbound 443 only.
- `metadata_options { http_tokens = "required" }` (IMDSv2).
- An instance profile with `AmazonSSMManagedInstanceCore`, and `s3:GetObject` and `s3:PutObject` on `<bucket>/test/*` only.

```mermaid
flowchart LR
  you["Your laptop"] -->|"aws ssm start-session, IAM auth"| ssm["SSM service"]
  ssm -.->|"agent connects out through the NAT"| ec2["Test instance in private-a"]
  ec2 -->|"0.0.0.0/0"| nat["NAT gateway, then IGW"]
  nat --> hf["huggingface.co"]
  ec2 -->|"S3 prefix list"| ep["S3 gateway endpoint"]
  ep --> s3["S3 bucket"]
```

The SSM agent on the instance starts the connection to the SSM service. Thus the instance needs no inbound rule and no public IP.

Connect with `aws ssm start-session --target <instance-id>`, then:

1. `curl -sI https://huggingface.co` returns a status line. The path through the NAT gateway works.
2. `curl -s https://checkip.amazonaws.com` returns the EIP of the NAT gateway.
3. `head -c 500M /dev/urandom | aws s3 cp - s3://<bucket>/test/500m.bin`, then `aws s3 cp s3://<bucket>/test/500m.bin - > /dev/null`.
4. On the host, read the NAT metric `BytesInFromDestination` (namespace `AWS/NATGateway`) for the last 15 minutes. It must not show the 500 MB. The S3 traffic used the endpoint.
5. `aws ec2 describe-instances --instance-ids <id> --query 'Reservations[].Instances[].PublicIpAddress'` shows no address. Nothing on the internet can reach the instance.

Delete `test/500m.bin` from the bucket after the test.

### Security controls of Day 1

- No instance has a public IP.
- The default SG has no rules.
- No SSH. SSM gives access, and it checks your IAM identity.
- The test instance requires IMDSv2.
- The bucket blocks public access, encrypts all objects, refuses requests without TLS and keeps versions.
- The test role can only read and write `test/*` in the bucket.
- The budget sends alerts at $50 and $80.
- The flow logs record the accepted and rejected traffic.

### Traps

- AZ names map to different zones in each account. Use AZ IDs.
- A subnet with no route table association uses the main route table. Associate each subnet.
- The S3 gateway endpoint works only for buckets in us-east-1.
- ECR API calls go through the NAT gateway. Only the image layers use the S3 endpoint.
- If you add an endpoint policy later, it must also allow the S3 bucket that holds the ECR layers. Read the ECR docs for its name before you write the policy.
- A NACL rule cannot refer to a prefix list.
- If AWS adds the flow log statement to the bucket policy itself, the next apply of `infra/persistent` deletes it. Put the statement in Terraform.
- Do not change the DNS settings of the VPC after nodes join.

### Cost of Day 1

The NAT gateway costs $0.045 for each hour ([`vpc.md`](vpc.md)). Four hours cost about $0.18. The EIP, the test instance and the flow logs add a few cents. The S3 traffic through the endpoint is free.

### Read

- [How Amazon VPC works](https://docs.aws.amazon.com/vpc/latest/userguide/how-it-works.html)
- [Subnet CIDR blocks](https://docs.aws.amazon.com/vpc/latest/userguide/subnet-sizing.html)
- [Route tables](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Route_Tables.html)
- [NAT gateways](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-gateway.html)
- [Gateway endpoints for S3](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)
- [Security groups](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html) and [network ACLs](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-network-acls.html)
- [Flow logs](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs.html)
- [EKS networking requirements](https://docs.aws.amazon.com/eks/latest/userguide/network-reqs.html)
- This lab: [`vpc.md`](vpc.md) and [ADR 0004](adr/0004-private-vpc-one-nat-and-an-nlb-in-front-of-agentgateway.md)

## Day 2: EKS, Flux, ACK and the weights

- Terraform: EKS and one t4g.medium system node (on-demand, private subnets). The core add-ons. The ACK controller roles and their Pod Identity associations. The Flux Operator and the FluxInstance.
- CI: a GitHub Actions job builds, checks and pushes the OCI artifact to GHCR.
- Flux: the ACK controllers for IAM, SQS, EventBridge and EKS.
- ACK: the vLLM S3 role, and a role for the Job that copies the weights.
- Job: copies the weights from Hugging Face to S3, one time. The download goes through the NAT gateway and costs about $1.39 ([`vpc.md`](vpc.md)).
- Security: EKS access entries for the cluster access. Pod Identity for the pod roles.
- Check: `flux get all -A` shows all objects ready. The ACK resources show `ACK.ResourceSynced` true. `aws s3 ls s3://<bucket>/ --recursive --summarize` shows about 30.9 GB of weights.

## Day 3: GPU nodes and rungs 1 to 3

- ACK: the Karpenter IAM role, the SQS interruption queue, the EventBridge rules.
- Flux: Karpenter, the EC2NodeClass and the NodePools (g6e, spot first), the NVIDIA device plugin. Pin the GPU AMI to v20261112 ([handoff](handoff/gpu-inference-2026-12-08.md)).
- Then rungs 1 to 3: baseline, chunked prefill, FP8 KV cache.
- Security: Karpenter uses only the subnets with the discovery tag, which are private.
- Check: a GPU test pod runs `nvidia-smi`. The bench Job writes the TTFT of rungs 1 to 3.

## Day 4: caching and routing

- Rungs 4 to 6: prefix caching, pre-warm, LMCache CPU offload.
- Rungs 7 and 8: prefix-aware routing over 2 pods, the gateway overhead. The time-slicing lab.
- Check: the TTFT of rungs 4 to 8.

## Day 5: edge, bring-up, 1M context, write-up

- Flux: the AWS Load Balancer Controller and the NLB. The NLB SG allows only your IP. agentgateway checks an API key.
- Bring-up: SOCI parallel pull, and weights from S3 compared with weights from a model image.
- One 1M-context session on g6e.12xlarge. It needs 48 vCPU of quota.
- The write-up: the ladder chart with the measured numbers next to the estimates.
- Check: OpenCode works through the gateway. The ladder chart has measured numbers.

## Open questions

1. Day 5 has 4 phases. Move Phase 9 (bring-up) and Phase 11 (write-up) to a Day 6?
2. Regional or zonal NAT gateway? A regional one needs no public subnet before Day 5. Compare the price for 3 AZs with one zonal NAT gateway on the host first.
3. Self-installed ACK through Flux (ADR 0005), or managed ACK through EKS Capabilities? The managed option has an hourly charge for each capability and for each managed resource.
4. Limit the public endpoint of the EKS API to your IP (`public_access_cidrs`)? No ADR has this yet.
5. The weights copy Job needs a write role. ADR 0005 does not list it. Add it as an ACK role?
6. Are the flow logs optional or required?
