# Karpenter Resources

## Knowledge

- [Karpenter docs, v1.15.3 source](https://github.com/aws/karpenter-provider-aws/tree/v1.15.3/website/content/en/docs)
  The official docs at the release tag. Use for: NodePools, scheduling, disruption, NodeClaims, capacity buffers, NodeOverlays, metrics and settings. The live site is [karpenter.sh](https://karpenter.sh/docs/).
- [Karpenter source, v1.15.2](https://github.com/kubernetes-sigs/karpenter/tree/v1.15.2)
  The core controller and the KWOK cloud provider (`kwok/`). Use for: anything where the docs and the behavior differ. Node repair and the consolidation timing are such cases.
- [Research note: Karpenter with the KWOK provider on k3s](../../docs/research/karpenter-kwok-k3s.md)
  The facts measured for this course, and the places where the docs and the code differ. Use for: "why does the lab show X when the docs say Y?"
- [EKS user guide: Auto Mode](https://docs.aws.amazon.com/eks/latest/userguide/automode.html), [built-in NodePools](https://docs.aws.amazon.com/eks/latest/userguide/set-builtin-node-pools.html), [create a NodePool](https://docs.aws.amazon.com/eks/latest/userguide/create-node-pool.html) and [upgrades](https://docs.aws.amazon.com/eks/latest/userguide/auto-upgrade.html)
  What AWS runs for you in Auto Mode. Use for: lesson 13 and for interview questions about Auto Mode.
- [Karpenter docs: migrating from Cluster Autoscaler](https://karpenter.sh/docs/getting-started/migrating-from-cas/) and [getting started](https://karpenter.sh/docs/getting-started/getting-started-with-karpenter/)
  The Helm install, the IAM setup and the migration steps. Use for: `reference/eks-design.html` and for interview questions about a migration.
- [KWOK](https://kwok.sigs.k8s.io/)
  The fake-kubelet project. Use for: stages and fake node behavior.

## Wisdom (Communities)

- [#karpenter on the Kubernetes Slack](https://kubernetes.slack.com/archives/C02SFFZSA2K) ([join](https://slack.k8s.io/))
  The channel that the Karpenter README names for questions about configuration and troubleshooting. Use for: questions that the docs do not answer, and to read real production problems.
- [Karpenter working group](https://github.com/kubernetes-sigs/karpenter#working-group-meetings)
  Meetings every two weeks. Use for: the direction of alpha features such as node repair and capacity buffers.

## Gaps

- This list has no blog, talk or video yet. The `aws/karpenter-provider-aws` README lists talks, but they are older than Karpenter v1.
- No case study yet of a real Karpenter migration from the Cluster Autoscaler. The official guide gives only the steps.
