# NLB idle timeout, EKS endpoint access and the Prometheus remote-write receiver

Question: Which network settings does a load test from a laptop need, when a vLLM pool behind an NLB scales from zero? How must the EKS API endpoint be set so that only one IP reaches it and the nodes stay inside the VPC? For the GPU inference lab (`code/gpu-inference/docs/network.md`).

Related: [aws-vpc-eks-lab-facts](aws-vpc-eks-lab-facts.md): the VPC facts of Day 1. This note adds the EKS endpoint access.
Related: [aws-edge-protection-nlb](aws-edge-protection-nlb.md): Shield Standard and the CloudFront timeouts. This note adds the NLB idle timeout.
Related: [keda-llm-inference-autoscaling](keda-llm-inference-autoscaling.md): the EPP request TTL of 60 s, the other timeout on the scale-from-zero path.
Related: [eks-private-endpoint-laptop-access](eks-private-endpoint-laptop-access.md): the access paths when the public endpoint is off, and Session Manager port forwarding.

Research date: 2026-12-10.

Evidence tags: [doc] a page that was opened. [src] a repo file or a schema that was read. [unverified] no primary source was opened.

## NLB TCP idle timeout

From [Update the TCP idle timeout](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/update-idle-timeout.html) [doc]:

- "If no data is sent through the connection by either the client or target for longer than the idle timeout, the connection is closed."
- "The default idle timeout value for TCP flows is 350 seconds." The range is 60 to 6000 seconds.
- "The connection idle timeout for TLS listeners is 350 seconds and can't be modified."
- The listener attribute is `tcp.idle_timeout.seconds`.
- Above 350 s, the connection tracking timeout of the target ENI (`TcpEstablishedTimeout`) must be equal or longer. "On Nitro V6+ instances, the default connection tracking timeout is 350 seconds." A mismatch makes the target ENI drop the connection state silently.

So a request that waits minutes for a cold start needs a TCP listener with a longer idle timeout. A TLS listener cannot do it.

## AWS Load Balancer Controller annotations

From [`docs/guide/service/annotations.md`](https://github.com/kubernetes-sigs/aws-load-balancer-controller/blob/main/docs/guide/service/annotations.md) on `main` [src]:

- `service.beta.kubernetes.io/aws-load-balancer-listener-attributes.${Protocol}-${Port}` sets listener attributes. Example: `...listener-attributes.TCP-80: tcp.idle_timeout.seconds=400`.
- "Only attributes defined in the annotation will be updated." To reset a default, set its value again.
- `loadBalancerSourceRanges` "will be ignored in case preserve client IP is not enabled". Preserve client IP is off by default for `ip` targets.
- Without a security groups annotation, the controller creates one frontend security group that allows the source ranges to the listen ports.

## EKS API endpoint access

From [Cluster API server endpoint](https://docs.aws.amazon.com/eks/latest/userguide/cluster-endpoint.html) [doc]:

- Public on, private off (the default): node-to-API traffic leaves the VPC. If public access CIDRs are set, AWS recommends to also turn on the private endpoint.
- Public on, private on: requests from inside the VPC "use the private VPC endpoint". The public endpoint stays reachable, and public access CIDRs limit it.
- Public off, private on: `kubectl` must come from inside the VPC or a connected network.
- Public access CIDRs do not affect the private endpoint. The cluster security group controls the private endpoint and the kubelet API (`kubectl port-forward`, `exec`, `logs`).
- The private endpoint needs `enableDnsHostnames` and `enableDnsSupport` on the VPC.
- An IPv4 cluster accepts only IPv4 CIDRs in `publicAccessCidrs`.

## Prometheus remote-write receiver

From the `monitoring.coreos.com/v1` `Prometheus` schema of prometheus-operator v0.95.2 (flux-schema-catalog) [src]:

- `spec.enableRemoteWriteReceiver` turns on the remote-write receiver. It needs Prometheus v2.33.0 or later.
- The schema warns that it is "not considered an efficient way of ingesting samples" and fits "specific low-volume use cases". The numbers of one load client fit that case.

## Not verified

- The timeout of the Envoy `ext_proc` call to the EPP while the EPP holds a request at 0 pods, in Envoy Gateway v1.10.0. A code search found no result. [unverified]
- The connection tracking timeout of a t4g.large ENI. t4g is not Nitro v6, so the default is probably longer than 350 s. [unverified]
- Whether TCP keepalive probes count as data for the NLB idle timeout. [unverified]
