---
status: accepted
---

# API keys in Secrets Manager, and your IP only in Terraform

The gateway checks an API key and your IP. Both must exist each day on a new cluster. Neither can go into Git, because the repo is public. ADR 0015 puts every value of `config/` into Git and into the OCI artifacts. So the API keys stay in AWS Secrets Manager, and External Secrets Operator (ESO) copies them into the cluster. Your IP goes only into a security group that Terraform makes at `just up`. The research is in [`gateway-api-keys-and-client-ip-sources.md`](../../../../docs/research/gateway-api-keys-and-client-ip-sources.md).

## Decision

- **What an API key is.** A random string, 32 random bytes in hex. It has no meaning. Envoy only compares it with the values in the Secret `api-keys`. Each entry name in that Secret is a client ID (`opencode`, `k6`). Envoy puts the client ID in `x-client-id`, and the token limit counts per client ID.
- **How you make a key.** `just api-key <client>` makes a key with `openssl rand -hex 32` and adds it to the Secrets Manager secret `<cluster_name>/api-keys`, a JSON object `{"<client>": "<key>"}`. The recipe writes the key to a local file with mode 600 for the client, and never prints it. Run it again to rotate the key.
- **Where the keys live.** The Secrets Manager secret is in the `storage` component, so it stays when `just down` runs. Terraform makes the secret with no value, so the keys are not in the Terraform state.
- **How they reach Envoy.** ESO runs as a cluster add-on. ACK makes its IAM role (read only that secret) and its Pod Identity association. A `SecretStore` (AWS Secrets Manager, no `auth` section) and an `ExternalSecret` with `dataFrom.extract` make the Secret `api-keys` each day.
- **Your IP.** `just up` reads your current public IP and passes it to the `network` component as `TF_VAR_client_ip`. Terraform makes the security group `<cluster_name>-nlb`, which allows TCP 443 from that IP only. The Service of Envoy names the group by its `Name` tag (`aws-load-balancer-security-groups`), with `aws-load-balancer-manage-backend-security-group-rules: "true"`. The IP is never in Git, in `config/` or in an artifact.
- **One IP check, at L4.** Envoy does no IP check. The security group stops every other IP at the NLB. The API key is the L7 check.

## Considered options

- **API keys with `kubectl` each day.** No new part, but a manual step on each `just up`, and the keys live only on the laptop.
- **SOPS in Flux.** No controller: Flux decrypts with a KMS key. But each key change is a commit, and the encrypted keys are in a public repo.
- **ESO with Bitwarden, as in part 3.** The same objects as part 3, but `just up` must create a bootstrap token Secret. Secrets Manager with Pod Identity needs no token.
- **Your IP in `config/`.** Simple, but it publishes your IP, and each change of your IP needs a commit.
- **Your IP in a ConfigMap with Flux `postBuild` substitution.** It keeps the IP out of Git, but it is a template, which ADR 0015 rejects.
- **`loadBalancerSourceRanges` and the Envoy `clientCIDRs` rule.** Both need your IP in the manifests.

## Consequences

- A Secrets Manager secret costs $0.40 each month.
- ESO is one more add-on on the system node.
- If your IP changes during a session, run `terraform apply` of `network` again, or `just up`.
- The security group belongs to Terraform, so the AWS Load Balancer Controller does not delete it with the NLB.
- The TLS certificate is still open (plan, open question 8).
- An API key is a shared secret, not a user sign-in. A JWT from Amazon Cognito can replace it later (plan, open question 10).
