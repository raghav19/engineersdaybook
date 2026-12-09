---
status: accepted
---

# Thin Terraform, then Flux and ACK

The lab must teach the GitOps model: AWS resources and add-ons are Kubernetes objects that Flux applies from Git. Terraform must do only what must exist before Flux can run.

## Decision

- Terraform (foundation): VPC, EKS, the system node group and the core EKS add-ons (vpc-cni, coredns, kube-proxy, eks-pod-identity-agent).
- Terraform also creates the IAM roles of the ACK controllers, the Flux Operator and the FluxInstance.
- Flux applies everything else from an OCI artifact. `dependsOn` sets this order:
  1. ACK controllers.
  2. ACK resources: Karpenter IAM, SQS queue, EventBridge rules, Pod Identity associations, the vLLM S3 role.
  3. Karpenter, then the NodePools.
  4. The NVIDIA device plugin and the AWS Load Balancer Controller.
  5. Envoy Gateway, Envoy AI Gateway, vLLM and the jobs.
- Charts install through Flux HelmRelease objects. All configuration is Kustomize bases and overlays.
- A GitHub Actions job builds, validates and pushes the OCI artifact to GHCR on each push.

## Considered options

- **Terraform for all IAM.** Fewer moving parts, but less to learn about ACK.
- **ACK for everything, also the persistent stack.** ACK would delete or orphan the S3 bucket when the cluster goes away each day.
- **Flux GitRepository on the public repo.** No publish step, but no validation gate before the cluster changes.

## Consequences

- `just down` order: suspend Flux, delete the workloads and NodePools, wait until no Karpenter node remains, delete the ACK resources and wait, then `terraform destroy`.
- A broken manifest stops at the CI job, before it reaches the cluster.
