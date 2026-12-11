# iron-proxy aws_auth: AWS calls from the sandbox with no AWS key in the sandbox

Question: can the agent run the AWS CLI through iron-proxy, with the real credentials only in the proxy? Where can the proxy get short-term credentials from an IAM Identity Center login?
Source: iron-proxy `v0.61.0`, the version that `.devcontainer/compose.yaml` pins. Read on 2026-12-11: https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/transform/awsauth/awsauth.go , https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/transform/awsauth/credprovider.go , https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/hostmatch/rule.go , https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/hostmatch/hostmatch.go . AWS SDK for Go v2: https://github.com/aws/aws-sdk-go-v2/blob/main/credentials/processcreds/provider.go . mise registry: https://github.com/jdx/mise/blob/main/registry/aws-cli.toml
Related: [aws-mcp-server-through-iron-proxy](aws-mcp-server-through-iron-proxy.md): the same transform signs the AWS MCP Server (`aws-mcp.us-east-1.api.aws`) again. That host needs its own rule.
Related: [iron-proxy-secret-sources](iron-proxy-secret-sources.md): the `secrets` transform swaps a placeholder. AWS SigV4 needs a new signature, so it needs `aws_auth`.

## Answer

Yes. The transform `aws_auth` signs AWS requests again.

- The client signs with placeholder keys. The proxy reads the region and the service from the placeholder signature, removes it, and signs again with real credentials.
- The source `credentials_provider: {type: workload_identity}` uses the default credential chain of the AWS SDK for Go v2. That chain reads `credential_process` from a config file.
- The static source (`access_key_id` and `secret_access_key`) has no session token. It cannot use the short-term credentials of Identity Center. [inference] from `staticSourceProvider`.
- Our design: on the host, `aws configure export-credentials --format process` writes the role credentials to the secrets tmpfs. `credential_process = cat <file>` in the proxy reads them. The proxy then needs no SSO token and no network call for credentials.

## Facts

| Fact | Source |
|---|---|
| "The inbound request is expected to already carry a SigV4 signature produced by any AWS SDK using placeholder credentials." The transform strips it and re-signs. | [primary] `awsauth.go`, package comment |
| The region and the service come from `Credential=<key>/<date>/<region>/<service>/aws4_request`, or from the query `X-Amz-Credential`. The scope must have 5 parts split by `/`. | [primary] `awsauth.go`, `parseCredentialPath` |
| A request that matches a rule and has no SigV4 signature gets `400` with `missing_sigv4`. | [primary] `awsauth.go`, `TransformRequest` |
| A credential error gets `502` with `credential_unavailable`. | [primary] `awsauth.go`, `rejectCredentialUnavailable` |
| `CONNECT` passes. The signing happens on the request after MITM. | [primary] `awsauth.go`, `TransformRequest` |
| Optional limits: `allowed_regions` and `allowed_services` (`403`). `unsigned_payload` and `allow_chunked_body` change the body hash. | [primary] `awsauth.go`, `config` |
| `workload_identity` loads `LoadDefaultConfig` at the first request, inside `aws.NewCredentialsCache`. An optional `region` is the only other key. | [primary] `credprovider.go` |
| The proxy dials the credential endpoints with its outbound guard, with no env proxy. | [primary] `credprovider.go`, `lazyDefaultChainProvider.Retrieve` |
| A rule with no `methods` matches all methods. `require_tls: true` is valid only on the rules of a credential transform. | [primary] `rule.go`, `isWildcard`, `CompileRulesAllowRequireTLS` |
| `*.example.com` matches each subdomain depth and `example.com`. Other patterns use `path.Match`. | [primary] `hostmatch.go`, `MatchGlob` |
| `credential_process` runs with `sh -c` on Linux. | [primary] `processcreds/provider.go` |
| mise installs the AWS CLI v2 as `aws-cli`, from `aqua:aws/aws-cli`. | [primary] `registry/aws-cli.toml` |

## Not checked

- A live run: the proxy image has `sh` and `cat` (the service `secrets-cleanup` runs `sh -c` in the same image), but I did not run `credential_process` in it.
- Whether `/v1/reload` builds a new credentials cache, so a new profile takes effect at once.
- Whether the processcreds provider returns an error or the expired credentials after the expiry time.
- A data perimeter deny with `aws:ResourceAccount` in the permission set, and which AWS-owned resources it blocks.
