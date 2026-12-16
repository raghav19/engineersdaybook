# The build plan

Status: draft for review.

This plan builds the lab in 5 study days. Each day adds one layer and ends with a check. The picture of each day shows the new parts in colour and the parts of earlier days in grey.

A **day** is one study day. A **phase** is one unit of work with its own branch and PR ([`CONTEXT.md`](../CONTEXT.md)). One day can cover parts of more than one phase.

## The days at a glance

```mermaid
flowchart LR
  d1["Day 1: VPC and storage"] --> d2["Day 2: EKS, add-ons, AMIs"]
  d2 --> d3["Day 3: the request path"]
  d3 --> d4["Day 4: model, cold start, rungs"]
  d4 --> d5["Day 5: load tests, 1M users"]
```

| Day | Build, then check |
|---|---|
| 1 | The budget, the S3 bucket, ECR and the VPC: subnets, internet gateway, NAT gateways, route tables, S3 gateway endpoint. Check: a private test instance reaches the internet through the NAT gateway of its AZ, and S3 through the endpoint. |
| 2 | EKS, the system node, the core add-ons, the node AMIs, Flux, CI and the ACK controllers. Check: Flux is ready, and ACK shows each resource as synced. |
| 3 | The request path in depth, with a small test model. The parts: Karpenter, the GPU nodes, KEDA, Envoy Gateway and its routes, the endpoint picker, the NLB, the API key, the WAF rules, the token limits, Prometheus and Grafana. Check: a request from your laptop goes through each hop and gets tokens. Each security check blocks what it must block. |
| 4 | The 27B model and the inference optimizations. The parts: the weights in S3, the two weight paths and the cold start, rungs 1 to 8, the 1M-context session. Check: the bring-up time of each weight path, and the TTFT of each rung for one user. |
| 5 | The load tests and the result. The parts: concurrent, gradual and burst tests, the second model. Then p50, p90, p95 and p99 of TTFT and TTFO, the network share, the capacity math to 1M users. Check: [the capacity model](capacity-model.md) has all its numbers. The write-up is complete. |

## Who builds what

```mermaid
flowchart TD
  ac["Terraform, bootstrap: state bucket, budget, CI roles"] --> p["Terraform, storage: weights bucket, ECR"]
  p --> v["Terraform, network: VPC"]
  v --> e["Terraform, cluster: EKS, system node, core add-ons, ACK controller roles, Flux"]
  e --> f["Flux: OCI artifact from GHCR"]
  f --> a["ACK: IAM roles, SQS, EventBridge, Pod Identity"]
  a --> k["Karpenter and NodePools: GPU nodes"]
  k --> w["Prometheus, Grafana, Envoy AI Gateway, vLLM, Jobs"]
```

- **Terraform** builds only what must exist before Flux can run.
- **Flux** applies all the rest from Git.
- **ACK** creates the AWS resources of the add-ons. It does not own the S3 bucket, because the bucket must live longer than the cluster ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)).
- **The `up` and `down` workflows** chain the Terraform components in GitHub Actions. You apply the root `accounts/dev/bootstrap/` one time from the host ([ADR 0018](adr/0018-values-in-terraform-roots-and-kustomize-overlays.md)).
- **You** write the Terraform and the manifests. The agent gives a brief and a check for each step. The agent sandbox holds no AWS credentials. The agent proxy signs its AWS calls with the role of `just aws-creds` ([The AWS API](../../../.devcontainer/docs/networking.md#the-aws-api)).

## Cost

Estimate for sessions of about 6 hours. It uses on-demand prices, so spot makes it lower. **No price is checked yet** (see below).

| Day | Estimate |
|---|---|
| 1 | Under $2: the 3 NAT gateways and a small test instance. |
| 2 | About $3: EKS, the 3 NAT gateways and the system node. |
| 3 | About $10: the base, the NLB, and 1 × g6e.xlarge for 4 hours. |
| 4 | About $40: the base, the weights download through the NAT gateway ($1.39), 2 × g6e.xlarge for 4 hours, and g6e.12xlarge for 2 hours. |
| 5 | About $19: the base, 2 × g6e.xlarge for 4 hours, and g6.xlarge for 2 hours. |
| Total | About $74, plus a few dollars each month for S3 and ECR storage. |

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

0. **The repo shape** ([ADR 0018](adr/0018-values-in-terraform-roots-and-kustomize-overlays.md)).
   - Copy `tools/` and `lib/workflow/` from part 3. Add `lib/workflow/terraform.just` and the root `justfile` (`up`, `down`).
   - Add the module `modules/storage/s3/` and the root `accounts/dev/bootstrap/`. The root calls the module for the state bucket and gives the values of the `dev` account as literals. The backend of the root has the bucket `gpu-inference-dev-tfstate` and the key `bootstrap.tfstate`.
   - Check: `terraform test` in `modules/storage/s3/` passes.
1. **`accounts/dev/bootstrap/`, from the host.**
   - The state bucket: versioning, SSE-S3, all 4 Block Public Access settings, "bucket owner enforced". A bucket policy that denies requests without TLS.
   - Budget: $100, email alerts at $50 and $80. It must exist before the NAT gateways, which cost money each hour.
   - The GitHub OIDC provider, the CI role (environments `lab-up` and `lab-down`) and the AMI bot role.
   - Set `AWS_PROFILE` to the `dev` account. Run `just accounts/dev/bootstrap/bootstrap`. It makes the empty bucket `gpu-inference-dev-tfstate` with the AWS CLI, then runs `just tf-apply`. The root imports the bucket. The state is in S3 from the first apply.
   - Check: `aws s3api get-public-access-block --bucket <state bucket>` shows 4 × `true`. `aws budgets describe-budgets --account-id <id>` shows the budget.
2. **`storage`: the root `accounts/dev/envs/dev/us-east-1/storage/`.**
   - Add `accounts/dev/backend.s3.tfbackend` with the bucket `gpu-inference-dev-tfstate`, the region and `use_lockfile = true`. The root names only its key, `dev/us-east-1/storage.tfstate`. `-backend-config=../../../../backend.s3.tfbackend` gives it the bucket.
   - The weights bucket: the root calls `modules/storage/s3/`. The same rules as the state bucket, with no versioning.
   - ECR repositories for the vLLM image, the model image and the Coraza Wasm filter. The Secrets Manager secret for the API keys, with no value ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
   - Check: `aws s3api get-public-access-block --bucket <weights bucket>` shows 4 × `true`.
3. **`network`: the backend and the VPC.**
   - Add the module `modules/network/` and the root `accounts/dev/envs/dev/us-east-1/network/`. The `backend "s3"` block of the root has only the key `dev/us-east-1/network.tfstate`.
   - `aws_vpc` `10.0.0.0/16` with DNS support and DNS hostnames on.
   - `aws_default_security_group` with no rules, so nothing gets open access by accident.
   - Check: `aws ec2 describe-vpc-attribute --vpc-id <id> --attribute enableDnsHostnames` shows `true`.
4. **The 6 subnets.**
   - Use the CIDRs above and the AZ IDs of Day 0 (`availability_zone_id`).
   - `map_public_ip_on_launch = false` on all 6.
   - Add the tags.
   - Check: `aws ec2 describe-subnets --filters Name=vpc-id,Values=<id> --query 'Subnets[].[CidrBlock,AvailabilityZoneId,MapPublicIpOnLaunch]'` shows 6 rows with `false`.
5. **The internet gateway and the public route table** (`0.0.0.0/0` to the internet gateway, 3 associations).
   - Check: `aws ec2 describe-route-tables` shows the route to `igw-…`.
6. **The NAT gateways and the private route tables.**
   - 3 × `aws_eip` and 3 × `aws_nat_gateway`, one in each public subnet. 3 private route tables: each one sends `0.0.0.0/0` to the NAT gateway of its AZ, and has one association, the private subnet of that AZ.
   - Check: the 3 NAT gateways are `available`. Each private route table shows the route to the `nat-…` of its AZ.
7. **The S3 gateway endpoint** on the 3 private route tables. No endpoint policy for now.
   - Check: each private route table has a route from `pl-…` to `vpce-…`.
8. **Flow logs (optional)** to the weights bucket, prefix `flow-logs/`. Put the log delivery statement in the bucket policy of `modules/storage/s3/`.
   - Check: after about 10 minutes, objects are under `flow-logs/`.
9. **The proof** (next section).
10. **The `up` and `down` workflows**, with `storage` and `network` for now. Day 2 adds `cluster`, and Day 3 adds the `flux` and `drain` jobs.
    - Check: a run of `up` makes the VPC. A run of `down` deletes it.
11. **Destroy.**
    - Delete `modules/network/test-instance.tf`. Run `just accounts/dev/envs/dev/us-east-1/network/tf-apply`.
    - Run `just accounts/dev/envs/dev/us-east-1/network/tf-destroy`, or the `down` workflow.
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

The test instance, in `modules/network/test-instance.tf`:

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
- If AWS adds the flow log statement to the bucket policy, the next apply of `storage` deletes it. Put the statement in Terraform.
- Do not change the DNS settings of the VPC after nodes join.

### Read

- [How Amazon VPC works](https://docs.aws.amazon.com/vpc/latest/userguide/how-it-works.html), [route tables](https://docs.aws.amazon.com/vpc/latest/userguide/VPC_Route_Tables.html), [subnet sizes](https://docs.aws.amazon.com/vpc/latest/userguide/subnet-sizing.html)
- [NAT gateways](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-gateway.html), [S3 gateway endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)
- [Security groups](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html), [network ACLs](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-network-acls.html), [flow logs](https://docs.aws.amazon.com/vpc/latest/userguide/flow-logs.html)
- [EKS networking requirements](https://docs.aws.amazon.com/eks/latest/userguide/network-reqs.html)
- This lab: [`network.md`](network.md), [ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)

## Day 2: EKS, the add-ons and the AMIs

![Day 2: EKS, Flux and ACK](diagrams/day-2.svg)

- **Terraform**: EKS and one t4g.large system node (on-demand, private subnets). The core EKS add-ons: VPC CNI, CoreDNS, kube-proxy and the Pod Identity Agent. They must run before any controller pod can start. The ACK controller roles and their Pod Identity associations. The Flux Operator and the FluxInstance.
- **AMIs** ([ADR 0014](adr/0014-al2023-nvidia-ami-pinned-and-updated-by-a-bot.md)): AL2023 on all nodes. The system node uses the arm64 AMI. The GPU nodes use the AL2023 NVIDIA AMI, pinned to `al2023@v20261204`. A scheduled CI workflow reads the SSM parameter of the latest release and opens a PR when it is newer. Its IAM role (GitHub OIDC, only `ssm:GetParameter`) is in the root `accounts/dev/bootstrap/`.
- **CI**: a GitHub Actions job checks the manifests and pushes the OCI artifact to GHCR.
- **Flux**: the ACK controllers for IAM, SQS, EventBridge and EKS. All other add-ons come from Flux, and ACK creates their AWS resources ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)).
- **Security**: the EKS endpoint is private only. The Day 1 test instance stays as the access node. The cluster security group allows TCP 443 from it. Open the Session Manager tunnel before `kubectl` and before the Terraform step that installs Flux ([the network doc](network.md#why-the-design-looks-like-this)). EKS access entries for cluster access. Pod Identity for the pod roles.
- **Check**: `flux get all -A` shows all objects ready. The ACK resources show `ACK.ResourceSynced` true. The core add-on pods in `kube-system` are ready.

## Day 3: the request path

![Day 3: Karpenter, GPU nodes, the front door and KEDA](diagrams/day-3.svg)

Day 3 builds every hop of a request in depth. vLLM serves a small test model from Hugging Face (Qwen3.5-0.8B), so the path works before the 27B weights are in S3.

- **ACK**: the Karpenter IAM role, the SQS interruption queue, the EventBridge rules.
- **Karpenter**: the EC2NodeClass and the NodePools (g6e, spot first). The EC2NodeClass selects the pinned `al2023@v20261204`, sets `FastImagePull: true` in the `NodeConfig` for SOCI, and sets `instanceStorePolicy: RAID0`, so that the images go on the NVMe disk. A NodePool disruption budget stops drift replacement during test runs. The NVIDIA device plugin.
- **Front door** ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)): Envoy Gateway v1.10.0 with the InferencePool values, then Envoy AI Gateway v1.3.0 ([ADR 0010](adr/0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md)). An `AIGatewayRoute` sends the model to an InferencePool. The endpoint picker: check that its image has the `flowControl` gate ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)). The AWS Load Balancer Controller and the NLB: the `EnvoyProxy` object sets the annotations, the security group that Terraform makes, and the TCP idle timeout. The settings are in [the network doc](network.md) and [the front door](front-door.md).
- **Security**: External Secrets Operator copies the API keys from Secrets Manager. A `SecurityPolicy` checks the API key ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)). A global rate limit (the rate limit service and Redis) limits the tokens.
- **WAF** ([the front door](front-door.md)): an `EnvoyExtensionPolicy` loads the Coraza Wasm filter 0.6.0 with the OWASP Core Rule Set. Start in detection mode, fix the false positives on prompts, then block.
- **KEDA**: a `ScaledObject` for the test pool, on the queue of the endpoint picker, from zero ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)). Set the timeout of each hop longer than the bring-up ([the network doc](network.md#a-request-while-the-pool-is-at-zero)).
- **Metrics**: `kube-prometheus-stack`. The Grafana dashboard: server TTFT from vLLM, the queue, the KV cache use ([ADR 0007](adr/0007-prometheus-and-grafana-in-the-cluster.md)).
- **Check**: a GPU test pod runs `nvidia-smi`. A request from your laptop gets tokens through the NLB, Envoy, the endpoint picker and vLLM. A request without the API key gets `401`, and a request from another IP cannot connect. In blocking mode, an SQL injection pattern in the query string gets a `403`, and a normal long prompt passes. The traps in [the front door](front-door.md#traps-to-check-on-day-3) pass. Requests over the token limit get a `429`. A request to the idle test pool waits and gets its first token without an error. Grafana shows the server TTFT.

## Day 4: the model, the cold start and the rungs

![Day 4: the 27B model, a second vLLM pod and the 1M context](diagrams/day-4.svg)

- **Weights**: an ACK role for the copy Job and the vLLM S3 role. The Job copies the 27B weights from Hugging Face to S3, one time.
- **Cold start**: the two weight paths ([the concepts doc](concepts.md#two-weight-paths)). (A) S3 and the Run:ai streamer. (B) a model image in ECR, SOCI parallel pull and an image volume. Record the bring-up time of each path.
- **Rungs 1 to 3**: baseline, chunked prefill, FP8 KV cache.
- **Rungs 4 to 6**: prefix caching, pre-warm, LMCache CPU offload.
- **Rungs 7 and 8**: prefix-aware routing over 2 pods, and the gateway overhead: a plain `HTTPRoute` against the `AIGatewayRoute`, both through the NLB, with the WAF filter. The time-slicing lab.
- **Pod count**: during the rungs, the 27B pool has a fixed pod count in Git and no `ScaledObject` ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)).
- **1M context**: one session on g6e.12xlarge. It needs 48 vCPU of quota.
- **Check**: `aws s3 ls s3://<bucket>/ --recursive --summarize` shows about 30.9 GB. The bring-up time of each weight path. The TTFT and the TTFO of each rung for one user, on the dashboard and in the load client results. The 1M session answers. `kubectl top node` shows that the system node has memory left.

## Day 5: the load tests and the result

![Day 5: the second model and the load tests](diagrams/day-5.svg)

- **Second model**: Qwen3.5-9B on a g6.xlarge (L4), in its own pool. An `AIGatewayRoute` rule selects the pool by the `model` field ([ADR 0008](adr/0008-a-second-model-after-the-ladder.md)).
- **KEDA**: a `ScaledObject` for each model pool, from zero.
- **Load tests** ([the capacity model](capacity-model.md)), with k6 on your laptop:
  - Concurrent and gradual tests on one pod. They give `C` and `R`.
  - The gradual test again on 2 pods, with prefix-aware routing. It gives `k` and `h`.
  - The burst test, with KEDA on. It gives `T_up`.
  - Read p50, p90, p95 and p99 of TTFT and TTFO for each step.
  - Record the AMI ID and the driver version of each node with the results.
- **Network share and TTFT by region**: split each TTFT into the network part and the server part.
  - Floor probes: a 1-token request each second during each run. The p50 of the probes is the network floor. p99 − p50 of the probes is the jitter.
  - Client TTFT: add random samples of the server TTFT (the vLLM histogram) and of the floor probes. Read the percentiles of the sums. Percentiles do not add, so add the samples.
  - Round trips: a kept connection needs about 1 RTT before the first token, plus the prompt upload. A new connection needs about 3 RTT (TCP, TLS 1.3, the request).
  - TTFT by region: replace your RTT with the RTT of the region in the sums. Then add delay and jitter on your laptop and run the load again, to check the model. TODO: check the `tc netem` (Linux) or Network Link Conditioner (macOS) settings at their docs, and get the RTT of each region from a published source.
- **Write-up**: the ladder chart with the measured numbers next to the estimates. Then the math of the capacity model for 1M users: the pods, the GPUs, the warm headroom for a burst, and the cost.
- **Check**: the same URL answers for `model=Qwen3.8-27B-FP8` and for `model=Qwen3.5-9B`. Under load, Karpenter adds a node of the right GPU type. The capacity model has all its numbers.

## Open questions

1. Closed: 5 days. Day 3 builds the whole request path with a small test model. Day 4 holds the 27B model and the rungs. Day 5 holds the load tests.
2. Closed: a zonal NAT gateway and a private route table in each AZ ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
3. Self-installed ACK through Flux (ADR 0005), or managed ACK through EKS Capabilities, which bills by the hour?
4. Closed: the EKS endpoint is private only. `kubectl` uses a Session Manager tunnel through the access node ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
5. The weights copy Job needs a write role. Add it to the ACK resources of ADR 0005?
6. Are the flow logs optional or required?
7. Closed: no AWS Global Accelerator. The NLB, its security group and Shield Standard are the edge ([the front door](front-door.md)).
8. Where does the TLS certificate come from? It is not in Git, and the cluster is new each day. Options: create it with `kubectl` each day, SOPS in Flux, or AWS Secrets Manager. The API keys are closed: Secrets Manager and External Secrets Operator ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
9. Closed: KEDA comes on Day 3 with the test pool, and the 1M session is on Day 4.
10. Later, after Day 5: user sign-in with a JWT in place of the API key. Amazon Cognito is the identity provider, and GitHub can be a sign-in option of it. Envoy checks the JWT with `SecurityPolicy.jwt`, and the token limit counts per user ID from a JWT claim. Check first: GitHub sign-in gives no OIDC ID token, so Cognito cannot use it as an OIDC provider with no extra part.
11. Rendered charts or a HelmRelease on the cluster? Part 3 renders each chart with `flate` in CI, so Flux applies plain manifests. Decide before Day 3.
