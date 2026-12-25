# iron-proxy secret sources and caching

Question: can iron-proxy get each real token from a secret manager at each request, and then erase it? Can it read from Bitwarden?
Source: iron-proxy `v0.61.0`, the version that `.devcontainer/compose.yaml` pins. Read on 2026-12-10: https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/transform/secrets/resolver.go , https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/transform/secrets/secrets.go , and the `op_resolver.go`, `op_connect_resolver.go`, `vault_kv_resolver.go` and `control_plane_resolver.go` files in the same folder.
Related: [iron-proxy-aws-auth](iron-proxy-aws-auth.md): the transform `aws_auth` signs AWS calls again. The `aws_sm` and `aws_ssm` sources here are not for that.
Related: [agent-sandbox-single-container](agent-sandbox-single-container.md): the secret custody of nono and iron-proxy. This note adds how iron-proxy gets and keeps a value.
Related: [agent-github-app-identity](agent-github-app-identity.md): uses the `file` source with `ttl: 5m` for a GitHub App token that a host timer writes again every 30 minutes.
Related: [nono-native-devcontainer](nono-native-devcontainer.md), section 15: 0.65.0 adds a Google Secret Manager source, and still no Bitwarden source. The systemd service `sandbox-proxy` now writes the files of the `file` sources.

## Answer

No to both.

- iron-proxy has no Bitwarden source.
- Each source keeps the value in the memory of the proxy after the first request. With no `ttl`, the proxy keeps the value until it stops. With a `ttl`, it gets the value again when the `ttl` expires. No source gets the value at each request and then erases it. The exception is `tenant_token`, which is for the tenancy mode only.
- A secret-manager source needs its own login in the proxy, for example a 1Password service account token or a Vault token. The proxy keeps that login for its full life.

## Facts

| Fact | Source |
|---|---|
| The source types are `env`, `file`, `control_plane`, `aws_sm`, `aws_ssm`, `vault_kv`, `1password`, `1password_connect` and `tenant_token`. | [primary] `secrets.go` lines 146 to 154 |
| A source gets its value at the first `Get`, not at start. "successTTL of 0 (empty ttlStr) caches the value forever after first success." | [primary] `resolver.go`, `buildLazySource` |
| After the `ttl` expires, the next request gets the value again. If that fails, the proxy serves the old value. | [primary] `resolver.go`, `cachedValue.Get` |
| After a failed first get, the proxy keeps the error for `failure_ttl`. The default is 1 minute. | [primary] `resolver.go`, `defaultFailureTTL` |
| The `file` source reads the file again at each start, at each `/v1/reload`, and at each `ttl` expiry. A changed file then changes the value with no restart. The `env` source has no `ttl`. | [primary] `resolver.go`, `fileBuilder` |
| `1password` uses a service account token. `vault_kv` reads the `VAULT_*` environment variables. `aws_sm` and `aws_ssm` use the default AWS config. | [primary] `op_resolver.go`, `vault_kv_resolver.go`, `resolver.go` |
| `tenant_token` returns the token of each request, with no cache. It is "only meaningful in tenancy mode". | [primary] `resolver.go`, `tenantTokenBuilder` |

## Not checked

- Whether a newer iron-proxy release than `v0.61.0` adds a no-cache mode.
- Whether Go zeroes the old value in memory after a `ttl` refresh. Go strings are immutable, so the old value stays in memory until garbage collection reuses it. This is [inference].
