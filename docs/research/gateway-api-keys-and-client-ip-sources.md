# Where the API keys and the client IP of the GPU lab gateway come from

Question: The Envoy `SecurityPolicy` of the GPU inference lab (`code/gpu-inference/`) checks an API key and the client IP. Where do the keys and the IP come from, when the repo is public and the cluster is new each day?

Related: [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): the `SecurityPolicy` fields and the filter order.
Related: [aws-edge-protection-nlb](aws-edge-protection-nlb.md): the NLB and its security group are the L4 edge of the lab.
Related: [config-layering-terraform-flux](config-layering-terraform-flux.md): all values are in `config/`, which is in Git. This note gives the two inputs that must stay out of it.

Research date: 2026-12-10.

Evidence tags: [src] a source file at a release tag that was opened. [inference] a conclusion from the sources, not stated in them.

## Short answer

- An API key is a random string that you make. Envoy only compares it. The Secret holds one entry for each client: the entry name is the client ID, the value is the key.
- External Secrets Operator (ESO) can copy a JSON secret of AWS Secrets Manager into that Secret each day. With EKS Pod Identity, the store needs no credentials in the cluster.
- The AWS Load Balancer Controller can attach a security group that Terraform makes, by its `Name` tag. Then the IP is a Terraform input at `just up`, and it never goes into Git or into an OCI artifact.

## 1. The API key format (Envoy Gateway v1.10.0)

- `APIKeyAuth.credentialRefs` is an Opaque Secret. "Each API key is stored in the key representing the client id." If two Secrets have the same client, the first one wins. [src] [`api_key_auth_types.go`](https://github.com/envoyproxy/gateway/blob/v1.10.0/api/v1alpha1/api_key_auth_types.go)
- `forwardClientIDHeader` adds a header with the client ID as its value. `sanitize` removes the key before the request goes on. [src] same file
- So nothing in the key itself has a meaning. Any random string works, for example 32 random bytes in hex. [inference]

## 2. The keys from Secrets Manager (External Secrets Operator v2.15.0)

- With EKS Pod Identity, you give the ESO controller a role with `secretsmanager:GetSecretValue` and related actions, and create a Pod Identity association for the `external-secrets` service account. [src] [`aws-access.md`](https://github.com/external-secrets/external-secrets/blob/v2.15.0/docs/provider/aws-access.md)
- The `SecretStore` then has no `auth` section. `serviceAccountRef` cannot be used with Pod Identity. [src] same file
- `dataFrom.extract` copies all keys of one JSON secret into one Kubernetes Secret. [src] [`all-keys-one-secret.md`](https://github.com/external-secrets/external-secrets/blob/v2.15.0/docs/guides/all-keys-one-secret.md)
- So one Secrets Manager secret `{"opencode": "<key>", "k6": "<key>"}` becomes the Secret `api-keys` with the client IDs `opencode` and `k6`. [inference]

## 3. The client IP in a Terraform security group (AWS Load Balancer Controller v3.7.0)

- `service.beta.kubernetes.io/aws-load-balancer-security-groups` attaches the given security groups to the NLB. "Both name and ID of securityGroups are supported. Name matches a `Name` tag, not the `groupName` attribute." [src] [`annotations.md`](https://github.com/kubernetes-sigs/aws-load-balancer-controller/blob/v3.7.0/docs/guide/service/annotations.md)
- With that annotation, `aws-load-balancer-manage-backend-security-group-rules` defaults to `false`. It must be set to `"true"`, or you add the node rules yourself. [src] same file
- With that annotation, the controller ignores `load-balancer-source-ranges` and the prefix list annotation. Without it, the controller makes its own group from `spec.loadBalancerSourceRanges`, and the default is `0.0.0.0/0`. [src] same file
- So the Service holds only the group name. The IP is in the group, which Terraform makes. [inference]

## Not checked

- An apply of the annotation by name on a real cluster.
- The ESO Helm chart values for the service account name at v2.15.0.
