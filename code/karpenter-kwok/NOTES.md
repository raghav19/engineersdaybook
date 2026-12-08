# Notes

Preferences that the learner stated:

- Hands-on and scenario-based. Each lesson shows a real-world problem, not theory.
- All practice on the k3s cluster of the host, with KWOK fake nodes. The cluster can be repurposed.
- Working labs only: test every command from cluster setup to the last scenario before you give a lesson.
- Write in ASD-STE100 Simplified Technical English. Follow `/writing-for-agents` for the README.
- The goal is the resume. Tie each lesson to a skill that a DevOps or FinOps interview asks about.
- Explain the "why" of each manifest field: what it does, what happens when you leave it out, and its EKS equivalent. Put it in the lab YAML comments and in the Why section.
- Show the EKS design behind each KWOK step: install, NodePool against node groups, subnets and zones. See `reference/eks-design.html`.
- No "write the manifest yourself" tasks. The learner reads and runs the lab manifests.

Working notes:

- The tests ran on a k3d cluster with `rancher/k3s:v1.37.2-k3s1`, not on the host cluster. The first host run is the first real test.
- The lesson pages were not checked in a browser. The host has no headless browser.
- The commands and outputs in `lessons/*.html` came from the tested lab guides with no change. The check compared all 75 blocks.
