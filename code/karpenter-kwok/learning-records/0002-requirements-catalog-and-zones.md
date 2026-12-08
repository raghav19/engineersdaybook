# Requirements narrow the catalog, and subnets and spreads set the zones

The learner can explain how Karpenter matches NodePool requirements against a catalog of instance types before a node exists. They can explain why one wide NodePool serves both CPU-heavy and memory-heavy pods. They can also explain how subnets, the catalog, the NodePool and the pod spread together decide the zones. Build on this: the next lessons can use custom labels, team NodePools and spread rules without explaining them again.

**Evidence**: a `/teach` session after lessons 01 to 03. The learner restated these rules in their own words: "we set the subnets via the EC2 node class and then filter further for instance types", and "the zone constraint was never met because a node of that type couldn't be created". Their notes on the session were correct after a review.

**Misconceptions corrected**:

- Karpenter is an EKS add-on. It is a Helm chart. EKS Auto Mode is the managed version.
- The NodeClass holds "the family of nodes". It holds the cloud settings. The family is a NodePool requirement.
- The `karpenter.sh/unregistered` taint waits for the node to be Ready. It waits for registration.
- You plan price-per-performance per instance type. Karpenter makes that choice. You plan the pod requests, wide requirements, real prices and limits.
- You need one NodePool for each node shape (CPU, memory). You need a new NodePool only for different rules.
- Subnets in 3 zones spread the nodes. Only the pod spread does.

**Implications**: the learner chose run-and-read lessons over writing manifests (see `NOTES.md`). Check recall with Predict and Check yourself questions, not with write tasks.
