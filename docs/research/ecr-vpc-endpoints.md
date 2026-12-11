# ECR VPC endpoints and the S3 gateway endpoint

Question: Which VPC endpoints does an image pull from ECR use? Which one saves the NAT charge? For the GPU inference lab (`code/gpu-inference/docs/network.md`).

Related: [aws-lab-cost-and-ecr-facts](aws-lab-cost-and-ecr-facts.md): the interface endpoint price is now checked: $0.01 per hour for each AZ and $0.01 per GB.

Related: [aws-vpc-eks-lab-facts](aws-vpc-eks-lab-facts.md): the S3 gateway endpoint is free and works in one region. This note adds why ECR layer pulls use it.

Research date: 2026-12-10.

Evidence tags: [doc] a page that was opened. [unverified] no primary source was opened.

## The endpoints of ECR

From [Amazon ECR interface VPC endpoints (AWS PrivateLink)](https://docs.aws.amazon.com/AmazonECR/latest/userguide/vpc-endpoints.html) [doc]:

- ECR has two interface endpoints (AWS PrivateLink). No gateway endpoint for ECR exists.
  - `com.amazonaws.<region>.ecr.dkr`: the Docker Registry API. `push` and `pull` use it. It needs a private DNS name.
  - `com.amazonaws.<region>.ecr.api`: the ECR API, for example `DescribeImages` and `CreateRepository`.
- "Amazon ECR uses Amazon S3 to store your image layers." A pull gets the manifest from ECR, then the layers from S3. The layer bucket is `prod-<region>-starport-layer-bucket`.
- So an image pull from a private subnet also needs the S3 gateway endpoint `com.amazonaws.<region>.s3`, or a NAT.
- The security group of an interface endpoint must allow port 443 from the private subnets.

## What this means for the lab

- The lab has the S3 gateway endpoint. So the layers, which are almost all the bytes of a pull, already skip the NAT gateway and its charge for each GB.
- Without the ECR interface endpoints, only the manifest and the token calls go through the NAT gateway. These are small.
- Two ECR interface endpoints in 3 AZs are 6 endpoint network interfaces, and each one has an hourly charge.

## Not verified

- The hourly and the per-GB price of an interface endpoint in us-east-1. The sandbox proxy refused the AWS PrivateLink pricing page. [unverified]
