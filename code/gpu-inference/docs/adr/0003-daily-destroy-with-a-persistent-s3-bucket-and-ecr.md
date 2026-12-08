---
status: accepted
---

# Daily destroy with a persistent S3 bucket and ECR

The cost must stay low. An idle EKS cluster, NAT gateway and GPU node cost money every hour.

## Decision

- `just up` creates the daily stack (foundation and platform). `just down` destroys it at the end of each session.
- The persistent stack stays. It holds one S3 bucket (model weights, Terraform state of the daily stack) and the AWS budget. It also holds the ECR repositories (vLLM image, model image, SOCI indexes).
- The persistent stack is a separate Terraform root with a local state file on the host.

## Considered options

- **Destroy everything.** Each day would download about 28.5 GB of weights and rebuild the SOCI indexes.
- **Keep the EKS control plane for the week.** It saves the daily create time but costs $0.10 for each hour, also at night.

## Consequences

- Each session starts with a create time of the daily stack. Phase 9 measures the bring-up part.
- `just down` must run in a fixed order (ADR 0005), or the VPC delete fails.
