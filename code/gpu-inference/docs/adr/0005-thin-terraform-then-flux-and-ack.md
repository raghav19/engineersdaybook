---
status: accepted
---

# Thin Terraform, then Flux and ACK

The lab must teach the GitOps model: AWS resources and add-ons are Kubernetes objects that Flux applies from Git. Terraform must do only what must exist before Flux can run.

## Decision

- Terraform (the `network` and `cluster` components, [ADR 0015](0015-config-as-flat-data-and-one-folder-for-each-component.md)): VPC, EKS, the system node group and the core EKS add-ons (vpc-cni, coredns, kube-proxy, eks-pod-identity-agent).
- Terraform also creates the IAM roles of the ACK controllers, their Pod Identity associations, the Flux Operator and the FluxInstance.
- Flux applies everything else from an OCI artifact. `dependsOn` sets this order:
  1. ACK controllers.
  2. ACK resources: Karpenter IAM, SQS queue, EventBridge rules, Pod Identity associations, the vLLM S3 role, the External Secrets Operator role.
  3. Karpenter, then the EC2NodeClass and the NodePools.
  4. The cluster add-ons: the NVIDIA device plugin, the AWS Load Balancer Controller, External Secrets Operator, KEDA, Prometheus and Grafana.
  5. The front door: Envoy Gateway, then Envoy AI Gateway, the rate limit service, Redis and the API keys (`ExternalSecret`).
  6. The workloads: the InferencePools and the endpoint pickers, the routes and policies, vLLM, the KEDA ScaledObjects and the jobs.
- Charts install through Flux HelmRelease objects. All configuration is Kustomize bases and overlays.
- A GitHub Actions job builds, validates and pushes the OCI artifact to GHCR on each push.

## Considered options

- **Terraform for all IAM.** Fewer moving parts, but less to learn about ACK.
- **ACK for everything, also the kept components.** ACK would delete or orphan the S3 bucket when the cluster goes away each day.
- **Flux GitRepository on the public repo.** No publish step, but no validation gate before the cluster changes.

## Consequences

- `just down` order: suspend Flux, delete the workloads and NodePools, wait until no Karpenter node remains, delete the ACK resources and wait, then `terraform destroy`.
- A broken manifest stops at the CI job, before it reaches the cluster.
