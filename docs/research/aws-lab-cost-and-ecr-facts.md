# AWS cost facts for the GPU lab: us-east-1 prices, cost allocation tags, ECR lifecycle and scanning, `*.api.aws` hosts

Question: What do the Phase 1 parts of the GPU inference lab (`code/gpu-inference/`) cost in us-east-1? How do cost allocation tags give a daily view by tag? How does an ECR lifecycle policy select images, and what does scanning cost? Which AWS API hosts does the sandbox proxy block?
Source: the AWS Price List API (`aws pricing get-products`, region us-east-1), run on 2026-12-11. [Activating cost allocation tags](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/activating-tags.html), [Cost Explorer](https://docs.aws.amazon.com/cost-management/latest/userguide/ce-what-is.html), [ECR lifecycle policy examples](https://docs.aws.amazon.com/AmazonECR/latest/userguide/lifecycle_policy_examples.html), [ECR basic scanning](https://docs.aws.amazon.com/AmazonECR/latest/userguide/image-scanning-basic.html), [ECR pricing](https://aws.amazon.com/ecr/pricing/), all read on 2026-12-11. AWS CLI 2.43.6 `--debug` output for the endpoint hosts.
Related: [ecr-vpc-endpoints](ecr-vpc-endpoints.md): its open item, the interface endpoint price, is checked here.
Related: [aws-vpc-eks-lab-facts](aws-vpc-eks-lab-facts.md): the NAT rate is now checked for us-east-1.

Evidence tags: [measured] the output of a command that was run. [doc] a page that was opened. [inference] a conclusion from the facts above it.

## Prices in us-east-1 (Price List API)

| Item | Price | Evidence |
|---|---|---|
| NAT gateway (zonal, and regional) | $0.045 per hour, $0.045 per GB | [measured] |
| Public IPv4 address (in use or idle) | $0.005 per hour | [measured] |
| t4g.nano, Linux, on demand | $0.0042 per hour | [measured] |
| S3 Standard storage | $0.023 per GB-month (first 50 TB) | [measured] |
| ECR storage | $0.10 per GB-month | [measured] |
| VPC interface endpoint | $0.01 per hour for each AZ, $0.01 per GB (first PB) | [measured] |

- Phase 1 with the VPC up (3 NAT gateways, 3 Elastic IPs, 1 t4g.nano): about $0.16 per hour. [inference]
- 31 GB of weights: $0.71 per month in S3, $3.10 per month as an image in ECR. A download through a NAT gateway costs $1.39. [inference]
- 2 ECR interface endpoints in 3 AZs: $0.06 per hour. [inference]

## Cost allocation tags and Cost Explorer

- A user-defined tag shows in the billing data only after you activate its key (console, or the `UpdateCostAllocationTagsStatus` API). The activation applies to all values of the key. [doc]
- The key shows on the cost allocation tags page up to 24 hours after you tag the resources. The activation takes up to 24 hours more. [doc]
- The Cost Explorer console is free. Each paginated API request costs $0.01. The data refreshes at least once every 24 hours. [doc]
- In the account of 2026-12-11, the user-defined key `Name` was listed and inactive. The account is the management account of its organization. [measured]

## ECR lifecycle policies

- A rule selects images by `tagStatus` (`tagged`, `untagged`, `any`), optional tag patterns, and a count: `sinceImagePushed` (age) or `imageCountMoreThan` (keep the newest N). The action is `expire` or `transition`. [doc]
- The rules run in `rulePriority` order. An image that a higher rule selects is not seen by a lower rule. [doc] (examples "Filtering on all images", Example B)
- AWS gives an example with two rules: untagged images with `sinceImagePushed` 1 day, then `any` with `imageCountMoreThan` 1. The result keeps the newest image. It also expires the untagged images older than 1 day. [doc]

## ECR scanning and the free tier

- Basic scanning: one scan of an image in 24 hours, scan on push included. Up to 100,000 images in 24 hours for each registry. [doc]
- The ECR pricing page names no charge for basic or enhanced scanning. [doc] Enhanced scanning uses Amazon Inspector, which bills on its own. [inference]
- The free tier gives new customers 500 MB a month of private repository storage for one year. [doc]

## AWS API hosts outside `*.amazonaws.com`

- `aws freetier …` calls `https://freetier.us-east-1.api.aws`. [measured]
- `aws bcm-dashboards …` calls `https://bcm-dashboards.us-east-1.api.aws`. [measured]
- The proxy rule `*.amazonaws.com` does not match these hosts, so the proxy refused both calls on 2026-12-11. Each host needs an allow rule and an `aws_auth` rule, as `aws-mcp.us-east-1.api.aws` has. [measured]
