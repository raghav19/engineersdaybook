---
status: accepted
---

# Karpenter is the only node autoscaler

GPU nodes are expensive and must exist only while a GPU pod needs them. The instance type must follow the pod: g6e.xlarge for one GPU, g6e.12xlarge for four.

## Decision

- Karpenter starts and stops all GPU nodes. Spot first, on-demand when spot has no capacity.
- One Terraform managed node group (t4g.medium, on-demand) runs Flux, ACK, Karpenter and the gateway.
- No Cluster Autoscaler.

## Considered options

- **Cluster Autoscaler with one node group for each instance type.** It resizes fixed groups. It needs a group for each GPU shape, and it is slower to start a node.
- **EKS Auto Mode.** It runs a managed Karpenter. It hides the parts that this lab wants to learn, and it adds a fee for each node.

## Consequences

- Karpenter needs IAM roles, an SQS interruption queue and EventBridge rules. ACK creates them (ADR 0005).
- `just down` must wait until Karpenter removes all its nodes before `terraform destroy`.
- ADR 0007 changes the system node to t4g.large, because it also holds Prometheus and Grafana.
