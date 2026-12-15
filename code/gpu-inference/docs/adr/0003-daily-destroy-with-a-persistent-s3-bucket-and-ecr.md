---
status: accepted
---

# Daily destroy, with kept S3 buckets and ECR

The cost must stay low. An idle EKS cluster, NAT gateway and GPU node cost money every hour.

## Decision

- `up` creates the daily components (`network`, `cluster` and all that Flux applies). `down` deletes them at the end of each session.
- The kept components stay. `bootstrap` holds the state bucket, the budget and the CI roles of each account ([ADR 0018](0018-values-in-terraform-roots-and-kustomize-overlays.md)). `storage` holds the weights bucket and the ECR repositories (vLLM image, model image, SOCI indexes) of each region ([ADR 0015](0015-config-as-flat-data-and-one-folder-for-each-component.md)).

## Considered options

- **Destroy everything.** Each day would download about 28.5 GB of weights and rebuild the SOCI indexes.
- **Keep the EKS control plane for the week.** It saves the daily create time but costs $0.10 for each hour, also at night.

## Consequences

- Each session starts with a create time of the daily components. Phase 9 measures the bring-up part.
- `just down` must run in a fixed order (ADR 0005), or the VPC delete fails.
