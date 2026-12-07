# Mission: Karpenter, hands-on, for a DevOps and FinOps resume

## Why

Configure and operate Karpenter with your own hands, so you can put it on your resume and answer interview questions from real experience. You practice on your own k3s cluster with KWOK fake nodes, so the practice costs nothing.

## Success looks like

- From the events and the log, you explain how a pending pod becomes a node.
- You write a NodePool that puts pods on spot, falls back to on-demand and caps the cost.
- You cut node cost with consolidation, and you protect a critical pod from it.
- You roll a node image upgrade with budgets and a change window, as EKS Auto Mode does.
- You read Karpenter events, logs and metrics to explain any decision.
- You say what changes on EKS and on EKS Auto Mode.

## Constraints

- About 2 hours of hands-on time for all 13 lessons.
- Only the k3s cluster on the host. You can repurpose it for the lab.
- Scenario-based lessons with real output, not theory.
- All text in ASD-STE100 Simplified Technical English.

## Out of scope

- A real AWS account: `EC2NodeClass`, IAM, the SQS interruption queue.
