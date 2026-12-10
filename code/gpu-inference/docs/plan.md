# The build plan

Status: draft for review.

This plan builds the lab in 6 study days. Each day adds one layer and ends with a check. The picture of each day shows the new parts in colour and the parts of earlier days in grey.

A **day** is one study day. A **phase** is one unit of work with its own branch and PR ([`CONTEXT.md`](../CONTEXT.md)). One day can cover parts of more than one phase.

## The days at a glance

```mermaid
flowchart LR
  d1["Day 1: VPC"] --> d2["Day 2: EKS, Flux, ACK"]
  d2 --> d3["Day 3: GPU nodes, Grafana, front door, rungs 1-3"]
  d3 --> d4["Day 4: rungs 4-8"]
  d4 --> d5["Day 5: WAF, token limits, bring-up"]
  d5 --> d6["Day 6: 1M, second model, KEDA, write-up"]
```

| Day | Build, then check |
|---|---|
| 1 | Phase 2. The budget, S3, ECR and the VPC. Check: a private test instance reaches the internet through the NAT gateway and S3 through the endpoint. |
| 2 | Phase 3 and the ACK part of Phase 4. EKS, Flux, CI, ACK and the weights in S3. Check: Flux is ready, and about 30.9 GB of weights are in S3. |
| 3 | The rest of Phase 4, the front door of Phase 7 and 8, then Phase 5. Karpenter, GPU nodes, Prometheus and Grafana, the gateway, the NLB and the API key, rungs 1 to 3. Check: the load client on your laptop gets TTFT through the NLB, and Grafana shows it. |
| 4 | Phase 6 and the rest of Phase 7. Rungs 4 to 8. Check: the TTFT of rungs 4 to 8. |
| 5 | The rest of Phase 8, and Phase 9. The WAF, the token limits, OpenCode, the bring-up tests. Check: OpenCode works through the gateway. |
| 6 | Phases 10, 11 and 12. The 1M session, the write-up, the second model, KEDA. Check: one URL answers for both models, and an idle pool scales from zero. |

You asked for 5 days. The work needs 6, because the second model (Phase 12) is new and Day 5 was already full.

## Who builds what

```mermaid
flowchart TD
  p["Terraform, infra/persistent: S3, ECR, budget"] --> v["Terraform, infra/cluster: VPC"]
  v --> e["Terraform: EKS, system node, core add-ons, ACK controller roles, Flux"]
  e --> f["Flux: OCI artifact from GHCR"]
  f --> a["ACK: IAM roles, SQS, EventBridge, Pod Identity"]
  a --> k["Karpenter and NodePools: GPU nodes"]
  k --> w["Prometheus, Grafana, Envoy AI Gateway, vLLM, Jobs"]
```

- **Terraform** builds only what must exist before Flux can run.
- **Flux** applies all the rest from Git.
- **ACK** creates the AWS resources of the add-ons. It does not own the S3 bucket, because the bucket must live longer than the cluster ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)).
- **You** write the Terraform and the manifests. The agent gives a brief and a check for each step. The agent sandbox has no AWS credentials, so you run all AWS commands on the host.

## Cost

Estimate for sessions of about 6 hours. It uses on-demand prices, so spot makes it lower. **No price is checked yet** (see below).

| Day | Estimate |
|---|---|
| 1 | Under $2: the 3 NAT gateways and a small test instance. |
| 2 | About $4: EKS, the 3 NAT gateways, the system node, and the weights download through the NAT gateway ($1.39). |
| 3 | About $10: the base, and 1 × g6e.xlarge for 4 hours. |
| 4 | About $17: the base, and 2 × g6e.xlarge for 4 hours. |
| 5 | About $10: the base, the NLB, and 1 × g6e.xlarge for 4 hours. |
| 6 | About $29: the base, g6e.12xlarge for 2 hours, g6e.xlarge and g6.xlarge for 2 hours each. |
| Total | About $70, plus a few dollars each month for S3 and ECR storage. |

Rates used: EKS $0.10/h (ADR 0003) and each of the 3 NAT gateways $0.045/h (the Ohio rate). g6e.xlarge ~$1.861/h and g6e.12xlarge ~$10.493/h (research note, not checked). t4g.large ~$0.07/h and g6.xlarge ~$0.80/h (not checked).

To check the prices, run these on the host:

```sh
# On-demand price of one instance type in us-east-1
aws pricing get-products --region us-east-1 --service-code AmazonEC2 \
  --filters Type=TERM_MATCH,Field=instanceType,Value=g6e.xlarge \
            Type=TERM_MATCH,Field=regionCode,Value=us-east-1 \
            Type=TERM_MATCH,Field=operatingSystem,Value=Linux \
            Type=TERM_MATCH,Field=tenancy,Value=Shared \
            Type=TERM_MATCH,Field=preInstalledSw,Value=NA \
            Type=TERM_MATCH,Field=capacitystatus,Value=Used \
  --query 'PriceList[0]' --output text \
  | jq -r '.terms.OnDemand[].priceDimensions[].pricePerUnit.USD'

# Spot price now, for each AZ
aws ec2 describe-spot-price-history --region us-east-1 \
  --instance-types g6e.xlarge g6e.12xlarge g6.xlarge \
  --product-descriptions "Linux/UNIX" --start-time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  --query 'SpotPriceHistory[].[AvailabilityZone,InstanceType,SpotPrice]' --output table
```

## Day 0: pick the region and the AZs

Do this once, on the host, before Day 1.

1. Ask AWS for the vCPU quota (README, "Before Phase 2"). The approval can take days, and Day 3 needs it.
2. List the AZs that have the GPU. AZ names map to different zones in each account, so use the AZ IDs:

   ```sh
   aws ec2 describe-instance-type-offerings --region us-east-1 --location-type availability-zone-id \
     --filters Name=instance-type,Values=g6e.xlarge
   ```

3. Score the spot capacity of each AZ, from 1 (low) to 10 (high):

   ```sh
   aws ec2 get-spot-placement-scores --instance-types g6e.xlarge --target-capacity 2 \
     --region-names us-east-1 us-east-2 us-west-2 --single-availability-zone
   ```

4. Keep us-east-1 if 3 AZs have g6e and good scores. Otherwise, select the region with the highest scores.
5. Install the Session Manager plugin for the AWS CLI. Check: `aws sts get-caller-identity` shows your account.

## Day 1: the VPC

![Day 1: the budget, S3, ECR and the VPC](diagrams/day-1.svg)

### The VPC in short

The parts, from the outside in:

- **VPC**: your private IP range in one region (`10.0.0.0/16`).
- **Subnet**: one part of that range, in one AZ.
- **Route table**: rules of the form "to this address, go there". Each subnet uses one.
- **Internet gateway**: the door to the internet.
- **Public subnet**: its route table sends `0.0.0.0/0` to the internet gateway. Only this route makes it public.
- **Private subnet**: it has no route to the internet gateway.
- **NAT gateway**: lets a private subnet start connections out. Nothing outside can start a connection in.
- **S3 gateway endpoint**: a route that sends S3 traffic inside AWS. Free.
- **Security group (SG)**: a firewall on each network interface. It remembers connections.
- **Network ACL (NACL)**: a firewall on each subnet. It does not remember connections.

How AWS selects the path of a packet:

```mermaid
flowchart LR
  src["Pod in private-a"] --> sg{"SG allows out?"}
  sg -->|yes| nacl{"NACL allows out?"}
  nacl -->|yes| rt{"Route table: most specific match"}
  rt -->|"10.0.0.0/16"| vpc["Stays in the VPC"]
  rt -->|"S3 prefix list"| ep["S3 gateway endpoint"]
  rt -->|"0.0.0.0/0"| nat["NAT gateway, then internet gateway"]
```

The most specific route wins. An S3 address matches the S3 prefix list before `0.0.0.0/0`, so S3 traffic never goes through the NAT gateway.

Why the reply gets back in:

```mermaid
sequenceDiagram
  participant N as Node and its SG
  participant A as NACL of the subnet
  participant H as huggingface.co
  N->>A: TCP to port 443. The SG checks its outbound rules.
  A->>H: The NACL checks its outbound rules.
  H-->>A: Reply to a high port
  A-->>N: The NACL checks the reply again.
  Note over N: The SG lets the reply in with no rule.
```

The SG remembers the connection, so the reply needs no rule. The NACL does not, so it checks the reply again. This lab keeps the default NACL (allow all) and filters with SGs.

### The numbers

- `/16` has 65,536 addresses, `/19` has 8,192, `/24` has 256.
- AWS keeps 5 addresses in each subnet: the first 4 and the last.
- A `/19` starts where the third number is a multiple of 32.

| AZ | Private `/19` and public `/24` |
|---|---|
| a | `10.0.0.0/19` and `10.0.96.0/24` |
| b | `10.0.32.0/19` and `10.0.97.0/24` |
| c | `10.0.64.0/19` and `10.0.98.0/24` |

Each pod takes one IP from its subnet (VPC CNI), so the private subnets are large.

### What EKS needs from the VPC

- Subnets in 2 or more AZs.
- DNS support and DNS hostnames on, before any node joins.
- Tags: `kubernetes.io/role/elb=1` on the public subnets (for the NLB). `kubernetes.io/role/internal-elb=1` and `karpenter.sh/discovery=<cluster-name>` on the private subnets (Karpenter finds them by this tag).

### What changed since your last VPC

- **Regional NAT gateway**: a new mode with no public subnet that follows the workloads across AZs. Its price is not checked. ADR 0013 uses a zonal NAT gateway in each AZ.
- **S3 state locking**: from Terraform 1.11, `use_lockfile = true` locks the state in S3. No DynamoDB table.

Sources: [`aws-vpc-eks-lab-facts.md`](../../../docs/research/aws-vpc-eks-lab-facts.md).

### Build order and delete order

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

Terraform finds this order from the references. The NAT gateway does not refer to the internet gateway, so add `depends_on = [aws_internet_gateway.this]`. `terraform destroy` goes in the reverse order. From Day 3, `just down` must first delete the parts that Terraform did not create:

```mermaid
flowchart LR
  s["Suspend Flux"] --> d["Delete workloads and NodePools"]
  d --> k["Wait: no Karpenter node"]
  k --> a["Delete ACK resources and wait"]
  a --> t["terraform destroy"]
```

### Steps

Do each step, then its check.

1. **`infra/persistent`, local state.**
   - S3 bucket: versioning, encryption, all 4 Block Public Access settings, "bucket owner enforced". A bucket policy that denies requests without TLS.
   - ECR repositories for the vLLM image, the model image and the Coraza Wasm filter.
   - Budget: $100, email alerts at $50 and $80. It must exist before the NAT gateways, which cost money each hour.
   - Check: `aws s3api get-public-access-block --bucket <bucket>` shows 4 × `true`. `aws budgets describe-budgets --account-id <id>` shows the budget.
2. **`infra/cluster`: the backend and the VPC.**
   - `backend "s3"` with `use_lockfile = true`.
   - `aws_vpc` `10.0.0.0/16` with DNS support and DNS hostnames on.
   - `aws_default_security_group` with no rules, so nothing gets open access by accident.
   - Check: `aws ec2 describe-vpc-attribute --vpc-id <id> --attribute enableDnsHostnames` shows `true`.
3. **The 6 subnets.**
   - Use the CIDRs above and the AZ IDs of Day 0 (`availability_zone_id`).
   - `map_public_ip_on_launch = false` on all 6.
   - Add the tags.
   - Check: `aws ec2 describe-subnets --filters Name=vpc-id,Values=<id> --query 'Subnets[].[CidrBlock,AvailabilityZoneId,MapPublicIpOnLaunch]'` shows 6 rows with `false`.
4. **The internet gateway and the public route table** (`0.0.0.0/0` to the internet gateway, 3 associations).
   - Check: `aws ec2 describe-route-tables` shows the route to `igw-…`.
5. **The NAT gateways and the private route tables.**
   - 3 × `aws_eip` and 3 × `aws_nat_gateway`, one in each public subnet. 3 private route tables: each one sends `0.0.0.0/0` to the NAT gateway of its AZ, and has one association, the private subnet of that AZ.
   - Check: the 3 NAT gateways are `available`. Each private route table shows the route to the `nat-…` of its AZ.
6. **The S3 gateway endpoint** on the 3 private route tables. No endpoint policy for now.
   - Check: each private route table has a route from `pl-…` to `vpce-…`.
7. **Flow logs (optional)** to the bucket, prefix `flow-logs/`. Put the log delivery statement in the bucket policy of `infra/persistent`.
   - Check: after about 10 minutes, objects are under `flow-logs/`.
8. **The proof** (next section).
9. **Destroy.**
   - Delete `infra/cluster/test-instance.tf`. Run `terraform -chdir=infra/cluster apply`.
   - Run `terraform -chdir=infra/cluster destroy`.
   - Check: `aws ec2 describe-nat-gateways --filter Name=state,Values=available` is empty. S3, ECR and the budget are still there.

### The proof

```mermaid
flowchart LR
  you["Your laptop"] -->|"aws ssm start-session"| ssm["SSM service"]
  ssm -.->|"agent connects out through the NAT"| ec2["Test instance in private-a"]
  ec2 -->|"0.0.0.0/0"| nat["NAT gateway, internet gateway"]
  nat --> hf["huggingface.co"]
  ec2 -->|"S3 prefix list"| ep["S3 gateway endpoint"]
  ep --> s3["S3 bucket"]
```

The test instance, in `infra/cluster/test-instance.tf`:

- t4g.nano, Amazon Linux 2023 arm64 (SSM parameter `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64`), in private-a.
- No key pair. An SG with no inbound rule and outbound 443 only. IMDSv2 required.
- An instance profile with `AmazonSSMManagedInstanceCore`, and read and write on `<bucket>/test/*` only.

Connect with `aws ssm start-session --target <instance-id>`. Then:

1. `curl -sI https://huggingface.co` returns a status line: the NAT path works.
2. `curl -s https://checkip.amazonaws.com` returns the Elastic IP of the NAT gateway in the AZ of the test instance.
3. `head -c 500M /dev/urandom | aws s3 cp - s3://<bucket>/test/500m.bin`, then `aws s3 cp s3://<bucket>/test/500m.bin - > /dev/null`.
4. On the host, the NAT metric `BytesInFromDestination` (`AWS/NATGateway`) does not show the 500 MB: S3 used the endpoint.
5. The instance has no public IP: nothing on the internet can reach it.

Delete `test/500m.bin` after the test.

### Security of Day 1

- No instance has a public IP. The default SG has no rules.
- No SSH. SSM gives access and checks your IAM identity.
- IMDSv2 on the test instance. The test role reaches only `test/*`.
- The bucket blocks public access, encrypts, refuses requests without TLS and keeps versions.
- The budget alerts at $50 and $80.

### Traps

- AZ names differ between accounts. Use AZ IDs.
- A subnet with no route table association uses the main route table. Associate each subnet.
- The S3 endpoint works only for buckets in the same region.
- ECR API calls go through the NAT gateway. Only the image layers use the S3 endpoint.
- An endpoint policy must also allow the S3 bucket that holds the ECR layers. Read the ECR docs for its name first.
- If AWS adds the flow log statement to the bucket policy, the next apply of `infra/persistent` deletes it. Put the statement in Terraform.
- Do not change the DNS settings of the VPC after nodes join.

### Read

- [How Amazon VPC works](https://docs.aws.amazon.com/vpc/latest/userguide/how-it-works.html), [route tables](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Route_Tables.html), [subnet sizes](https://docs.aws.amazon.com/vpc/latest/userguide/subnet-sizing.html)
- [NAT gateways](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-gateway.html), [S3 gateway endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)
- [Security groups](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html), [network ACLs](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-network-acls.html), [flow logs](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs.html)
- [EKS networking requirements](https://docs.aws.amazon.com/eks/latest/userguide/network-reqs.html)
- This lab: [`network.md`](network.md), [ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)

## Day 2: EKS, Flux, ACK and the weights

![Day 2: EKS, Flux, ACK and the weights](diagrams/day-2.svg)

- **Terraform**: EKS and one t4g.large system node (on-demand, private subnets). The core add-ons. The ACK controller roles and their Pod Identity associations. The Flux Operator and the FluxInstance.
- **CI**: a GitHub Actions job checks the manifests and pushes the OCI artifact to GHCR.
- **Flux**: the ACK controllers for IAM, SQS, EventBridge and EKS.
- **ACK**: the vLLM S3 role, and a role for the Job that copies the weights.
- **Job**: copies the weights from Hugging Face to S3, one time.
- **Security**: EKS access entries for cluster access. Pod Identity for the pod roles.
- **Check**: `flux get all -A` shows all objects ready. The ACK resources show `ACK.ResourceSynced` true. `aws s3 ls s3://<bucket>/ --recursive --summarize` shows about 30.9 GB.

## Day 3: GPU nodes, Grafana and rungs 1 to 3

![Day 3: Karpenter, GPU nodes, Prometheus and Grafana](diagrams/day-3.svg)

- **ACK**: the Karpenter IAM role, the SQS interruption queue, the EventBridge rules.
- **Flux**: Karpenter, the EC2NodeClass and the NodePools (g6e, spot first), the NVIDIA device plugin, `kube-prometheus-stack`. Pin the GPU AMI to v20261112.
- **Grafana dashboard**: server TTFT from vLLM, client TTFT and TTFO from the load client, the queue, the KV cache use ([ADR 0007](adr/0007-prometheus-and-grafana-in-the-cluster.md)).
- **Front door** ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)): Envoy Gateway v1.10.0 with the InferencePool values, then Envoy AI Gateway v1.3.0 ([ADR 0010](adr/0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md)). An `AIGatewayRoute` sends the model to an InferencePool of one pod. The AWS Load Balancer Controller and the NLB: the `EnvoyProxy` object sets the annotations, `loadBalancerSourceRanges` and the TCP idle timeout. A `SecurityPolicy` checks the API key and your IP. The settings are in [the network doc](network.md) and [the front door](front-door.md).
- **Load client**: runs on your laptop. It reports TTFT, TTFO and the network floor, and pushes them to Prometheus by remote write.
- **Rungs 1 to 3**: baseline, chunked prefill, FP8 KV cache.
- **Capacity tests on one pod**: the concurrent test and the gradual test of [the capacity model](capacity-model.md). They give `C` and `R`.
- **Check**: a GPU test pod runs `nvidia-smi`. A request without the API key gets `401`, and a request from another IP cannot connect. The load client writes the TTFT, the TTFO and the floor of rungs 1 to 3, and Grafana shows them.

## Day 4: caching and routing

![Day 4: a second vLLM pod and prefix-aware routing](diagrams/day-4.svg)

- **Rungs 4 to 6**: prefix caching, pre-warm, LMCache CPU offload.
- **Flux**: the second vLLM pod and the prefix scorer of the endpoint picker. Before you write the EPP config, check that its image has the `flowControl` gate ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)).
- **Capacity tests on 2 pods**: the gradual test again, with prefix-aware routing ([the capacity model](capacity-model.md)). It gives `k` and `h`.
- **Rungs 7 and 8**: prefix-aware routing over 2 pods, and the gateway overhead: a plain `HTTPRoute` against the `AIGatewayRoute`, both through the NLB. The time-slicing lab.
- **Check**: the TTFT of rungs 4 to 8, on the dashboard and in the load client results. `kubectl top node` shows that the system node has memory left.

## Day 5: the edge and the bring-up

![Day 5: the WAF filter and the token limits](diagrams/day-5.svg)

- **Security**: a global rate limit (the rate limit service and Redis) limits the tokens.
- **WAF** ([the front door](front-door.md)): an `EnvoyExtensionPolicy` loads the Coraza Wasm filter 0.6.0 with the OWASP Core Rule Set. Start in detection mode, fix the false positives on prompts, then block. Measure rung 8 again with the filter.
- **Bring-up**: SOCI parallel pull, and weights from S3 compared with weights from a model image.
- **Check**: OpenCode on your laptop works through the gateway. In blocking mode, an SQL injection pattern in the query string gets a `403`, and a normal long prompt passes. The traps in [the front door](front-door.md#traps-to-check-on-day-5) pass. Requests over the token limit get a `429`. The bring-up times are recorded.

## Day 6: 1M context, a second model, the write-up

![Day 6: 1M context and a second model](diagrams/day-6.svg)

- **1M context**: one session on g6e.12xlarge. It needs 48 vCPU of quota.
- **Burst test**: the burst test of [the capacity model](capacity-model.md), with KEDA on. It gives `T_up`.
- **Write-up**: the ladder chart with the measured numbers next to the estimates, and the math of the capacity model for 1M users.
- **Network share and TTFT by region**: split each TTFT into the network part and the server part.
  - Floor probes: a 1-token request each second during each run. The p50 of the probes is the network floor. p99 − p50 of the probes is the jitter.
  - Client TTFT: add random samples of the server TTFT (the vLLM histogram) and of the floor probes. Read p50, p95 and p99 of the sums. Percentiles do not add, so add the samples.
  - Round trips: a kept connection needs about 1 RTT before the first token, plus the prompt upload. A new connection needs about 3 RTT (TCP, TLS 1.3, the request).
  - TTFT by region: replace your RTT with the RTT of the region in the sums. Then add delay and jitter on your laptop and run the load again, to check the model. TODO: check the `tc netem` (Linux) or Network Link Conditioner (macOS) settings at their docs, and get the RTT of each region from a published source.
- **Second model**: Qwen3.5-9B on a g6.xlarge (L4), in its own pool. An `AIGatewayRoute` rule selects the pool by the `model` field ([ADR 0008](adr/0008-a-second-model-after-the-ladder.md)).
- **KEDA**: a `ScaledObject` for each pool, on the queue of the endpoint picker, from zero ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)). Set the timeout of each hop longer than the bring-up that Day 5 measured ([the network doc](network.md#a-request-while-the-pool-is-at-zero)).
- **Check**: the same URL answers for `model=Qwen3.8-27B-FP8` and for `model=Qwen3.5-9B`. A request to an idle pool waits, gets its first token without an error, and the load client records the cold TTFT. Under load, Karpenter adds a node of the right GPU type.

## Open questions

1. Six days, or must it fit in five? To fit five, Phase 12 must go.
2. Closed: a zonal NAT gateway and a private route table in each AZ ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
3. Self-installed ACK through Flux (ADR 0005), or managed ACK through EKS Capabilities, which bills by the hour?
4. Closed: the public endpoint accepts only your IP, and the private endpoint is on ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
5. The weights copy Job needs a write role. Add it to the ACK resources of ADR 0005?
6. Are the flow logs optional or required?
7. Closed: no AWS Global Accelerator. The NLB, its security group and Shield Standard are the edge ([the front door](front-door.md)).
8. Where do the TLS certificate and the API keys come from? They are not in Git, and the cluster is new each day. Options: create them with `kubectl` each day, SOPS in Flux, or AWS Secrets Manager.
9. Day 6 is full, and KEDA adds to it. Does KEDA get a Day 7, or does the 1M session move?
