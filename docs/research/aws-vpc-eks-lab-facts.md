# AWS VPC facts for the EKS lab: regional NAT, reserved IPs, S3 gateway endpoint, EKS subnets, managed ACK

Question: Which VPC facts does Day 1 of the GPU inference lab (`code/gpu-inference/docs/plan.md`) need? What changed in AWS networking and in the Terraform S3 backend after 2026-12-08?

Related: [aws-lab-cost-and-ecr-facts](aws-lab-cost-and-ecr-facts.md): the us-east-1 prices of the NAT gateway (zonal and regional), public IPv4 and t4g.nano.

Related: [nlb-idle-timeout-and-eks-endpoint-access](nlb-idle-timeout-and-eks-endpoint-access.md): the EKS public and private endpoint access, the NLB idle timeout.
Related: [ecr-vpc-endpoints](ecr-vpc-endpoints.md): ECR has only interface endpoints. Its layers are in S3, so layer pulls use the S3 gateway endpoint.
Related: [terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md): `terraform plan` takes the state lock by default, so with `use_lockfile` the plan writes the lock object.

Research date: 2026-12-09.

Evidence tags: [doc] a page that was opened. [src] a repo file or a changelog that was read. [unverified] no primary source was opened.

## NAT gateway

- A public NAT gateway is in a public subnet and must have an Elastic IP at creation. "Connections must always be initiated from within the VPC containing the NAT gateway." ([NAT gateways](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-nat-gateway.html)) [doc]
- AWS has a **regional** availability mode. The older mode is now called **zonal**. ([Regional NAT gateways](https://docs.aws.amazon.com/vpc/latest/userguide/nat-gateways-regional.html)) [doc]
  - A regional NAT gateway needs no public subnet. AWS creates its route table with a route to the internet gateway.
  - It expands to an AZ when an ENI is in that AZ, and contracts from an AZ with no workload. An expansion can take up to 60 minutes. Until then, another AZ handles the traffic.
  - It supports up to 32 IP addresses for each AZ. A zonal NAT gateway supports 8.
  - It does not support private NAT and is not supported in constrained AZs.
  - CLI: `aws ec2 create-nat-gateway --vpc-id <id> --availability-mode regional`.
  - The page gives no price. It links to the VPC pricing page, which loads its tables with JavaScript. The price for each AZ is [unverified].

## Subnets

- AWS reserves 5 IPv4 addresses in each subnet. For `10.0.0.0/24`: `.0` network, `.1` VPC router, `.2` Amazon DNS server, `.3` future use, `.255` broadcast. ([Subnet CIDR blocks](https://docs.aws.amazon.com/vpc/latest/userguide/subnet-sizing.html)) [doc]
- The API changes a CIDR to its canonical form. `100.68.0.18/18` becomes `100.68.0.0/18`. [doc]

## S3 gateway endpoint

From [Gateway endpoints for Amazon S3](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html) [doc]:

- "There is no additional charge for using gateway endpoints."
- "A gateway endpoint is available only in the Region where you created it." The bucket must be in the same region.
- A network ACL rule cannot reference a prefix list.
- The default quota is 20 gateway endpoints for each region.
- Traffic from on-premises networks, from peered VPCs in other regions, or through a transit gateway cannot use the endpoint.

## EKS subnets

From [EKS networking requirements](https://docs.aws.amazon.com/eks/latest/userguide/network-reqs.html) [doc]:

- A cluster needs at least two subnets in different AZs.
- A change of `enableDnsHostnames`, `enableDnsSupport` or the DHCP domain name can change the private DNS name of running instances. Existing nodes keep their registered name. They can then fail authorization to the API server and become `NotReady`.
- A node group in a public subnet needs automatic public IP assignment on that subnet.

## Terraform S3 backend

- Terraform v1.10 added S3 native state locking ([CHANGELOG v1.10](https://github.com/hashicorp/terraform/blob/v1.10/CHANGELOG.md)) [src].
- Terraform v1.11: "S3 native state locking is now generally available. The `use_lockfile` argument enables users to adopt the S3-native mechanism for state locking." The DynamoDB arguments are deprecated ([CHANGELOG v1.11](https://github.com/hashicorp/terraform/blob/v1.11/CHANGELOG.md)) [src].
- developer.hashicorp.com did not open from the sandbox.

## Managed ACK (EKS Capabilities)

- "With EKS Capabilities, ACK is fully managed by AWS, eliminating the need to install, maintain, and scale ACK controllers on your clusters." ([ACK on EKS](https://docs.aws.amazon.com/eks/latest/userguide/ack.html)) [doc]
- "You are charged for each capability resource for each hour it is active." Kubernetes resources that a capability manages "are also billed at an hourly rate" ([EKS Capabilities](https://docs.aws.amazon.com/eks/latest/userguide/capabilities.html)) [doc]. The rates are [unverified].
