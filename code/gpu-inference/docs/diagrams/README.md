# Diagrams

| File | Use |
|---|---|
| `vpc.drawio` | Source of the VPC diagram in [the VPC doc](../vpc.md). The region box holds the VPC and, outside it, the EKS control plane, S3 and ECR. The VPC has 3 AZ columns. Each column has a public /24 subnet over a private /19 subnet. AZ a holds the only NAT gateway and the system node. Each public subnet has a dashed NLB box: the NLB comes in Phase 8. A yellow box lists the route tables. Arrows: the private subnet of AZ a goes to the NAT gateway, then to the internet gateway, then to the internet. The private subnets go to the S3 gateway endpoint, then to S3. Your laptop reaches the EKS control plane over the internet. Each arrow is straight or has right-angle bends. |
| `vpc.svg`, `vpc.png` | The same diagram as images. A script drew the SVG from the same coordinates as the `.drawio` file. The PNG is 2x with a white background (`just diagram-png`). After an edit of the `.drawio` file, export new images from draw.io. |
| `traffic-path.drawio` | Source of the request-path diagram in [the concepts doc](../concepts.md). Left to right: your laptop, the NLB (L4, dashed: Phase 8), agentgateway (L7), and the InferencePool with 2 vLLM pods. agentgateway asks the endpoint picker below it which pod has the prompt prefix. A dashed arrow over the top is the Phase 7 path through `kubectl port-forward`. Under the pool, Karpenter starts the GPU nodes, and S3 and ECR give the weights and images at start. |
| `traffic-path.svg`, `traffic-path.png` | The same diagram as images, made in the same way. |
