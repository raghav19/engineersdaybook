# EKS private-only endpoint: access from a laptop

Question: The EKS public endpoint is off, and only the private endpoint is on. How does `kubectl` on a laptop reach the API with no VPN, no SSH and no public IP? For the GPU inference lab (`code/gpu-inference/docs/network.md`, ADR 0004).

Related: [nlb-idle-timeout-and-eks-endpoint-access](nlb-idle-timeout-and-eks-endpoint-access.md): the three endpoint access modes and the cluster security group. This note adds the access paths for the private-only mode.

Research date: 2026-12-10.

Evidence tags: [doc] a page that was opened. [unverified] no primary source was opened.

## Private-only endpoint

From [Cluster API server endpoint](https://docs.aws.amazon.com/eks/latest/userguide/cluster-endpoint.html) [doc]:

- Public off, private on: "Any `kubectl` commands must come from within the VPC or a connected network."
- "The cluster's API server endpoint is resolved by public DNS servers to a private IP address from the VPC." So a laptop resolves the endpoint name, but it cannot reach the address.
- The private endpoint uses a Route 53 private hosted zone that EKS manages. The VPC needs `enableDnsHostnames`, `enableDnsSupport` and `AmazonProvidedDNS`.
- The cluster security group controls the private endpoint. Each access path needs an ingress rule for port 443 from its source.
- The page lists four access paths: a connected network (for example a transit gateway), an EC2 bastion host, an AWS Cloud9 IDE, and AWS CloudShell. For a private cluster, CloudShell starts an environment in the VPC that can reach the private endpoint. You open it from the EKS console.
- A bastion or an IDE must use an IAM principal that has Kubernetes access before you turn off public access.

## Session Manager port forwarding to a remote host

From [Start a session](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-sessions-start.html) [doc]:

- The document `AWS-StartPortForwardingSessionToRemoteHost` forwards a local port, through a managed node, to a remote host. The node needs SSM Agent 3.1.1374.0 or later. "The remote host isn't required to be managed by Systems Manager."
- Parameters: `host`, `portNumber`, `localPortNumber`. Example: `aws ssm start-session --target <instance-id> --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters '{"host":["<host>"],"portNumber":["3306"],"localPortNumber":["3306"]}'`.
- The laptop needs the Session Manager plugin for the AWS CLI.
- "Logging isn't available for Session Manager sessions that connect through port forwarding or SSH."

## kubeconfig through a tunnel

From the [kubeconfig (v1) reference](https://kubernetes.io/docs/reference/config-api/kubeconfig.v1/) [doc]:

- `server`: "the address of the kubernetes cluster (`https://hostname:port`)".
- `tls-server-name`: "used to check server certificate. If TLSServerName is empty, the hostname used to contact the server is used."

So `server: https://127.0.0.1:<local port>` with `tls-server-name: <endpoint hostname>` checks the EKS certificate through the tunnel.

## Not verified

- That the EKS API certificate lists the endpoint hostname as its subject alternative name, so `tls-server-name` passes. [unverified]
- That `kubectl exec`, `logs` and `port-forward` work through one forwarded TCP connection to the API server. They use the API server, which then calls the kubelet. [unverified]
- The cost of one t4g.nano that runs all month. [unverified]
