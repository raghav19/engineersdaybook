# nono as the native egress and secret layer of the devcontainer

Question: Can nono 0.84 replace iron-proxy in `.devcontainer/`, and so remove one or more of the three Compose services (`secrets-cleanup`, `proxy`, `agent`)? Which part of nono namespace isolation, network security, credential injection and SPIFFE support helps here?
Source: read on 2026-12-25. nono releases (GitHub API) and the release notes of `v0.84.0` (2026-12-16). The nono docs at the tag `v0.84.0` on https://github.com/nolabs-ai/nono : `docs/cli/features/namespace-isolation.mdx`, `networking.mdx`, `credential-injection.mdx`, `spiffe.mdx`, `docs/cli/internals/security-model.mdx`, `docs/cli/operations/containers.mdx`, `docs/cli/internals/containers.mdx`, `docs/cli/usage/troubleshooting.mdx`. The same four feature docs at `v0.83.0`, for a diff. The nono source at `v0.84.0`: `crates/nono/src/keystore.rs`, `crates/nono-proxy/src/spiffe.rs`. NEP-0004, NEP-0007 and NEP-0012 at `v0.84.0`. The `main` commits after `v0.84.0`. nono issues #2080, #2368 and PR #2391. The Docker default seccomp profile: https://github.com/moby/profiles/blob/main/seccomp/default.json . The installed CLI: `nono --version`, `nono run --help`, `nono proxy --help`, `nono profile schema`. Repo files: `.devcontainer/compose.yaml`, `.devcontainer/policy/agent.yaml`, `.devcontainer/configs/nono-agent.json`, `.devcontainer/gh-app-token.sh`.
Related: [agent-sandbox-single-container](agent-sandbox-single-container.md): this note checks its "keep two containers" verdict against nono 0.84.0. The verdict stays. The `--isolate net` failure is measured again on 0.84.0.
Related: [agent-sandbox-container-workload-identity](agent-sandbox-container-workload-identity.md): nono supports only JWT-SVIDs, so it cannot hold the X.509 SVID for mTLS. The ghostunnel recommendation stays.
Related: [podman-quadlet-devcontainer](podman-quadlet-devcontainer.md): the Podman default seccomp profile allows the namespace calls that the Docker profile blocks, so `--isolate` can possibly start there. This is not tested (2026-12-25).

## Answer

This answer is for nono around the whole container. For nono around the agent only, sections 9 to 12 have the spike results of 2026-12-25. `--isolate net` works with one seccomp change. Section 12 has the target profile and the credential service. Section 13 has a way around nono: the shared clone. Section 14 has the design of ADR 0007: `nono proxy` outside the devcontainer. Section 15 has the result: the owner rejected ADR 0007 and keeps iron-proxy in its container.

**Keep the three containers. nono 0.84.0 does not change the verdict of [agent-sandbox-single-container](agent-sandbox-single-container.md).**

1. **Nothing important changed since 2026-12-07.** nono `v0.84.0` (2026-12-16) is the latest release. `main` has no feature commit after it (checked 2026-12-25). The namespace isolation, SPIFFE, `aws_auth` and `nono proxy` docs are the same at `v0.83.0` and `v0.84.0`. The only additions in this area are `nono proxy --connection-info` and a split supervisor for microVM guests (`nono run --host vsock://...`, NEP-0007). [primary] [doc] [measured]
2. **Namespace isolation does not start in this container.** `--isolate` adds a user namespace and optional `net`, `loopback`, `ipc`, `uts` and `mounts` namespaces. It has no PID namespace. The Docker default seccomp profile allows `unshare`, `setns` and the new mount API only with `CAP_SYS_ADMIN`. The agent has `cap_drop: [ALL]`, so `nono run --isolate net` fails with "a seccomp filter on nono itself blocks unshare(2)". nono never falls back. [doc] [src] [measured]
3. **nono's own fix for that is the container.** The docs say: where unprivileged namespaces are not available, "create the namespace outside nono ... Examples: ... or the container itself". The `internal: true` network of `compose.yaml` is exactly such an outside namespace. [doc] [repo]
4. **nono wraps one process tree, not the container.** `--isolate`, the proxy and credential injection apply only to the child of `nono run` or `nono shell`. VS Code attaches with `docker exec`, and your shells and Herdr start from its terminals. So they are not children of PID 1. A nono entrypoint would not cover them. A nested `nono run` for the agent also fails inside a nono session. [doc] [inference] [measured: nono-docker-socket-block.md]
5. **The secret problem stays.** In one container, the nono supervisor holds the real tokens as the same uid as your shell. The secret source must also enter that container. The Docker network wall and the second uid go away. [doc] [inference]
6. **SPIFFE support is JWT-SVID only.** nono gets a JWT-SVID from the SPIRE Workload API and puts it in a header, or trades it for an OAuth2 token. X.509-SVID mTLS is "planned". So nono cannot present a client certificate to agentgateway. [doc] [src]
7. **`nono proxy` could replace the iron-proxy binary, not the container.** The docs point `nono proxy` at "workloads that provide their own OS-level isolation, such as Docker containers". That keeps three containers, and it loses three controls of `policy/agent.yaml`: the `upstream_deny_cidrs` list, the `*.amazonaws.com` signing rule, and the 5-minute re-read of the GitHub token file. [doc] [src] [repo]

**Hybrid:** nono `--isolate net,loopback` in the agent container, chained to iron-proxy with `--upstream-proxy 10.200.0.2:18080`. It would close one real gap. Today `configs/nono-agent.json` has no `network` key (PR #617 removed the port rule). So the agents can reach each TCP listener on the container loopback. It costs three things. The agent container needs a custom seccomp profile that allows `unshare` for every process in it. nono needs a second allowlist. The kernel attack surface gets larger. It removes no container. I do not recommend it now. Run the spike below first if the loopback gap matters.

**Smallest spike (not run):** on the host, start a throwaway container from the agent image on a copy of the `sandbox` network. Use the Docker default seccomp profile plus `unshare`, `clone` with namespace flags, `fsopen`, `fsmount` and `move_mount` without `CAP_SYS_ADMIN`. Inside it, run `nono run --isolate net,loopback --upstream-proxy 10.200.0.2:18080 --allow-domain api.github.com -- curl -sI https://api.github.com`. Then, in the same session, try to connect to a server on the container loopback (port 8000) that runs outside nono. Pass: `curl` gets an answer through iron-proxy, the loopback connect fails, and iron-proxy logs the CONNECT. Do not change the live `compose.yaml` for this.

## 1. Release and changes since 0.83.0

| Claim | Source |
|---|---|
| The newest releases are `v0.84.0` (2026-12-16) and `v0.83.0` (2026-12-03). The installed CLI is `nono 0.84.0`. | [primary] GitHub API `releases`, [measured] `nono --version` |
| After `v0.84.0`, `main` has only a Nix hash update, a release commit and a CI fix (to 2026-12-21). | [primary] GitHub API `commits?since=2026-12-16` |
| In this area, `v0.84.0` adds the guest and host sides of the split supervisor (PRs #2458, #2464, NEP-0007). The host side has a credential proxy for "host-supervised guests". It also adds signed remote session stops, explicit provider network narrowing that "enforce[s] OAuth capture" (#2448), and a draft NEP-0012 for workload federation. | [primary] `v0.84.0` release notes |
| The split supervisor needs a microVM with hybrid vsock (Firecracker, Cloud Hypervisor). The flag is `nono run --host vsock://2:<port>`. It does not apply to `runc` containers. NEP-0007 has the status "proposed". | [doc] NEP-0007, [measured] `nono run --help` |
| NEP-0012 is about the enrolment of a CI job to the nono platform with a GitHub OIDC token, for signed audits. It is not SPIFFE and not credential injection. | [doc] NEP-0012 (status "draft") |
| A diff of `namespace-isolation.mdx`, `spiffe.mdx` and `credential-injection.mdx` between `v0.83.0` and `v0.84.0` is empty. `networking.mdx` adds only the `--connection-info <FILE>` flag of `nono proxy`. | [measured] `diff` of the raw files |
| Issue #2080 (Landlock ABI 9, pathname Unix sockets) and PR #2391 (ABI V7 to V10) are still open. | [issue] GitHub API, 2026-12-25 |

## 2. Namespace isolation

| Claim | Source |
|---|---|
| `--isolate` takes "net, loopback, ipc, uts, mounts" and "always adds a user namespace". The profile key is `linux.isolate` with `network`, `loopback`, `ipc`, `uts`, `mounts`, `extra_masks`. There is no PID namespace. | [measured] `nono run --help`, `nono profile schema` (`LinuxIsolateConfig`) |
| With `net`, the namespace holds only loopback. "Host abstract Unix sockets ..., host netlink, and every direct IP protocol (TCP, UDP, ICMP, raw) are unreachable, on every kernel version." The only way out is a loopback listener that the supervisor serves with the session proxy. | [doc] `namespace-isolation.mdx`, `security-model.mdx` |
| `net` fails at start when the network is open, and with `--open-port`, `connect_port`, `listen_port` or `no_proxy`. It needs `--block-net` or a proxy policy. | [doc] `namespace-isolation.mdx`, "Networking inside the namespace" |
| `loopback` lets the command bind and connect on any TCP port of its own loopback. Nothing outside the namespace can connect to it, and the command cannot reach the host loopback. | [doc] `namespace-isolation.mdx`, "Local servers on loopback" |
| `mounts` puts empty tmpfs masks over `/run/user/<uid>`, `/tmp`, `/run/dbus`, the container runtime folders and the Docker socket paths. A grant below a mask is bound back. nono kills the session when the host removes a mask. | [doc] `namespace-isolation.mdx`, "Mount masks" |
| "Docker's and Kubernetes' default seccomp profiles block `unshare`." `mounts` also needs `fsopen`, `fsmount` and `move_mount`. | [doc] `namespace-isolation.mdx`, "Host requirements and failure" |
| The Docker default seccomp profile allows `clone`, `clone3`, `fsmount`, `fsopen`, `move_mount`, `setns` and `unshare` only when the container has `CAP_SYS_ADMIN`. Without it, `clone` is allowed only with no namespace flags. | [src] moby `profiles/seccomp/default.json` |
| In the live agent container (kernel 7.3.10, nono 0.84.0, `cap_drop: [ALL]`), `unshare -Urn true` gave "Operation not permitted". `nono run --isolate net --block-net -- true` failed: "creating the namespaces failed (Operation not permitted) ... a seccomp filter on nono itself blocks unshare(2) ... nono does not fall back". The probe ran inside the agent's own nono session (2 seccomp filters). The 2026-12-07 note got the same result outside nono. | [measured] |
| nono's fix for that case: "create the namespace outside nono with the privileges you already have and run an unchanged nono inside it, without `--isolate`. Examples: `sudo ip netns exec`, `systemd-run -p PrivateNetwork=yes`, or the container itself." | [doc] `namespace-isolation.mdx`, "Externally provisioned namespaces" |
| Isolation is "permanently opt-in": user namespaces "make more kernel interfaces reachable", and "for hostile multi-tenant code, use an outer boundary instead". Nested user and mount namespaces (`unshare -Um`) still work inside the sandbox. | [doc] `security-model.mdx`, `namespace-isolation.mdx` |
| Under the Sysbox runtime, which allows nested namespaces, `nono run` with the proxy fails at start (issue #2368, open). So a different runtime is not a quick way to get `--isolate`. | [issue] #2368 |
| A `net` namespace with only loopback gives a TCP Fast Open send to an outside address no route. So it closes the TFO race of the 2026-12-07 note for direct egress. The agent container's `internal: true` network already does that for every process. | [doc] [inference] |

## 3. Network security: nono and iron-proxy for this repo

| Control in `policy/agent.yaml` | nono 0.84.0 | Source |
|---|---|---|
| Domain allowlist with wildcards (`*.docker.com`) | Yes: `allow_domain`, `--allow-domain`, plus `block_domain` that runs first. | [doc] `networking.mdx`, [measured] `nono run --help` |
| Method and path rules (GitHub writes to one repository, no GraphQL, ghcr.io writes to one namespace) | Yes: `allow_domain` with a URL path glob, and endpoint rules on a credential route. The 2026-12-07 tests gave the same `403` results as iron-proxy. | [doc] `networking.mdx`, "Endpoint Filtering", [measured: agent-sandbox-single-container.md] |
| `upstream_deny_cidrs` (deny `10.0.0.0/8`, `192.168.0.0/16`, `100.64.0.0/10`, loopback) | No list. nono always denies the metadata addresses and link-local ranges. "Private network addresses (RFC1918 ...) are allowed." | [doc] `networking.mdx`, "Always-Denied Destinations" |
| DNS rebinding check | Yes: the proxy resolves the name and checks each IP against the deny list. | [doc] `networking.mdx`, `security-model.mdx` |
| TLS interception with a fixed CA from `init.sh` | Yes, with `--proxy-ca-cert` and `--proxy-ca-key`. The key must be ECDSA P-256 PKCS#8. Interception starts only for a route that needs L7. | [doc] `networking.mdx`, "Reusing a CA across runs" |
| A tunnel that the agent container reaches on the internal network | `nono proxy --listen <ADDR> --port <PORT>` with `--pass` (or `NONO_PROXY_PASS`). `--no-auth` is refused on a non-loopback address. | [doc] `networking.mdx`, "Standalone Proxy", [measured] `nono proxy --help` |
| Chain to another proxy | `--upstream-proxy <HOST:PORT>` and `--upstream-bypass`. Forwarded CONNECTs use the static allowlist. Metadata addresses stay denied. | [doc] `networking.mdx`, "External Proxy" |
| Reload of the policy with no restart (management API, `just` recipe) | Not found in the docs read. | Not checked |
| Audit log of each request | `nono audit show`, under `$HOME/.local/state/nono`. | [doc] [measured: agent-sandbox-single-container.md] |

## 4. Credential injection

| Claim | Source |
|---|---|
| A route takes exactly one of `credential_key`, `auth` (OAuth2), `aws_auth` (SigV4) or `spiffe`. `credential_key` sources: keyring name, `op://`, `bw://`, `apple-password://`, `keyring://`, `file://`, `env://`, `cmd://`. | [doc] `credential-injection.mdx`, "Custom Credential Definitions", `spiffe.mdx` |
| `bw://` uses the Bitwarden password manager CLI (`bw`). This repo uses Bitwarden Secrets Manager (`bws`, `configs/bws.toml`). | [doc] `credential-injection.mdx`, [repo] `gh-app-token.sh` |
| A `file://` secret "is read once — subsequent access is from the in-memory zeroized copy". So a 1-hour GitHub App token goes stale. iron-proxy re-reads the file with `ttl: 5m`. | [src] `keystore.rs`, `load_from_file`, [repo] `policy/agent.yaml` |
| `cmd://<name>` runs a host command in the supervisor, caches stdout for `cache_ttl_secs`, and injects it. A command such as `cat` of the token file with a 300 s TTL would match the iron-proxy refresh. | [doc] `credential-injection.mdx`, "CLI Command Capture", [inference] |
| The real secret lives in the supervisor memory as `Zeroizing<String>`. The child gets a phantom token or a local base URL. | [doc] `security-model.mdx`, "Credential Isolation" |
| `aws_auth` strips the agent's signature and signs again with SigV4. Credentials come from the standard AWS chain or a named `profile`, so `credential_process` in `policy/aws-config` would work. | [doc] `credential-injection.mdx`, "AWS SigV4 Signing" |
| `aws_auth` rejects the upstream `*.amazonaws.com` "when the profile loads". It accepts only `{service}.*.{domain}`, `*.s3.*.{domain}` and concrete hosts. So each AWS service needs its own route. iron-proxy signs all of `*.amazonaws.com` with one rule. | [doc] `credential-injection.mdx`, "Region-pinned and wildcard-region endpoints", [repo] `policy/agent.yaml` |
| The docs warn: do not route `sts` or ECR `GetAuthorizationToken` without an endpoint policy, because the agent gets usable credentials. The same risk applies to the iron-proxy rule today. | [doc] `credential-injection.mdx`, [inference] |

## 5. SPIFFE and SPIRE

| Claim | Source |
|---|---|
| "JWT-SVIDs are currently supported." nono gets a JWT-SVID per request from the Workload API socket. It injects the token as a bearer header (`spiffe` block), or trades it for an OAuth2 token (`auth.client_assertion`, RFC 7523). | [doc] `spiffe.mdx` |
| "X.509-SVID support (mTLS connector with atomic rotation) is planned as a future `SpiffeAuthConfig` variant." The schema has only `type`, `workload_api_socket`, `audience`, `inject_header`, `credential_format`, `svid_hint`. | [src] `spiffe.rs` header, [measured] `nono profile schema` |
| "nono (the supervisor process) is the registered workload — not the process inside the sandbox." The docs example uses the `unix:uid` selector. | [doc] `spiffe.mdx` |
| So nono cannot be the mTLS client for an agentgateway listener that requires a client X.509 SVID. A JWT path needs a JWT policy on the gateway and an OIDC discovery provider on SPIRE. | [inference] from `spiffe.mdx` and [agent-sandbox-container-workload-identity](agent-sandbox-container-workload-identity.md) |

## 6. nono around the whole container session

| Claim | Source |
|---|---|
| Namespace isolation works with `nono run` and `nono shell` only. `nono wrap` rejects `linux.isolate`. Domain filtering also needs the supervised mode. | [doc] `namespace-isolation.mdx`, "Limits", `networking.mdx`, "Limitations" |
| The container docs show nono inside a container that wraps one agent command: "The container flags harden the container itself. The `nono run` arguments ... restrict what the agent can reach inside it. Both apply." No doc page describes nono as the entrypoint of a whole dev environment. | [doc] `operations/containers.mdx` |
| The design guidance: "Use a container or microVM when the threat model includes adversarial code escaping the same-user, shared-kernel boundary." | [doc] `security-model.mdx`, "Design Guidance" |
| The VS Code Dev Containers extension starts its server and terminals with `docker exec`. Your shells and Herdr start from those terminals. These processes are not children of the container entrypoint, so a `nono run` entrypoint does not cover them. | [inference] |
| `nono run` does not start inside a nono session. So an outer nono entrypoint would block the stricter agent profile `configs/nono-agent.json`. | [measured: nono-docker-socket-block.md] |

## 7. Per container

| Service | Can nono remove it? | What you lose |
|---|---|---|
| `secrets-cleanup` | No. It removes the host tmpfs token files when the sandbox stops. A nono design still needs a host secret source. In one container, the file or env var would be readable by your shell and VS Code. | n/a |
| `proxy` (iron-proxy) | Only by a move of secret custody into the agent container (rejected, ADR 0004), or by a swap to a `nono proxy` container (same count). | The internal-network wall and the second uid (move). Or `upstream_deny_cidrs`, the `*.amazonaws.com` rule, the token file re-read and the reload API (swap). |
| `agent` | No. | n/a |

## 8. The nono setup for agents, compared with this devcontainer

Added on 2026-12-25 from `docs/cli/internals/containers.mdx`, `docs/cli/operations/containers.mdx` and `docs/cli/usage/troubleshooting.mdx` at `v0.84.0`.

| Claim | Source |
|---|---|
| For "AI coding agents (Claude, Aider, etc.)" the docs recommend "nono (or both for extra isolation)". For "Interactive development" they recommend nono alone. The example is `nono run --allow-cwd -- claude-code` on the host, with no container. | [doc] `internals/containers.mdx`, "Summary" |
| In this model, the human shell and the editor run on the host, outside nono. nono wraps the agent command only. | [doc] `internals/containers.mdx`, [inference] |
| The container pattern of the docs is one container for each agent run: `docker run --rm ... ghcr.io/nolabs-ai/nono run --allow-cwd --block-net -- my-agent`, or a Dockerfile with `ENTRYPOINT ["nono", "run", "--allow", "/work"]`. The container holds nono and the agent only. | [doc] `operations/containers.mdx`, "Run an agent", `internals/containers.mdx`, "Using Both Together" |
| In a container, the credentials come from `env://`, `file://` or `op://`, and the nono proxy injects them so "the agent process never receives it". | [doc] `operations/containers.mdx`, "Credentials in containers" |
| The two docs do not agree about the capability for domain filtering in Docker. `internals/containers.mdx` says to add `--cap-add=SYS_PTRACE`. `troubleshooting.mdx` says the new handoff "does not use `pidfd_getfd` or require `CAP_SYS_PTRACE`". | [doc] |
| No doc page describes a long-lived devcontainer where the human shell, VS Code and the agent share one container. This repo uses that model, so the "one container, nono as the wall" pattern of the docs does not map to it directly. | [doc] [inference] |
| The main reason of ADR 0004 is that the shell, VS Code and Herdr share the container and the uid with the nono supervisor. In the per-agent container pattern of the docs, no other process shares the container, so that reason does not apply. The TCP Fast Open race and the RFC1918 allowance still apply. | [inference] from [agent-sandbox-single-container](agent-sandbox-single-container.md) and section 3 |

The spike in [nono-native-spike](nono-native-spike/README.md) tests this pattern on rootful Docker: namespace isolation with one seccomp change, credential injection from a file, endpoint rules and the domain allowlist. It ran on 2026-12-25. Sections 9 to 12 have the results.

## 9. Spike results

Measured on 2026-12-25 on the host: kernel 7.3.10, Docker 29.10.1 (rootful, `runc`), nono 0.84.0, the agent image of `compose.yaml`. The containers were throwaway, on the default bridge network, with `cap_drop: [ALL]`, `no-new-privileges` and a read-only root. All rows are [measured]. The files in [nono-native-spike](nono-native-spike/README.md) give the first two rows. The other rows come from extra scripts that are not in the repo.

**The design works for the agent.** With `unshare` and `setns` added to the Docker default seccomp profile, `nono run --isolate net` starts, and the nono proxy is the only network of the agent.

| Test | Result |
|---|---|
| Tests 0 to 10, corrected profile | All pass, in both runs. Test 1 gives `ISOLATE-FAILED` with the default seccomp profile and `ISOLATE-OK` with the change. |
| Test 5, first profile | **Failed.** `https://api.github.com/rate_limit` gave `200`. A credential route opens its host. `endpoint_rules` limit only the credential: a request that matches no rule goes to the host without the credential. An anonymous `POST /markdown` also gave `200`. With an `allow_domain` entry that has `endpoints`, both gave `403`. |
| The network namespace of the agent | Its own namespace, with only `lo` and no route. |
| Direct egress from the agent | All blocked: TCP to a private and a public address, UDP DNS, a TCP Fast Open send, raw ICMP, a listener on the container loopback, an abstract Unix socket, and `setns` to the namespace of the supervisor. Outside nono, the TCP, DNS, loopback and abstract socket controls worked. nono with no `--isolate` blocked the same list. |
| TCP Fast Open race (section "Measured" of [agent-sandbox-single-container](agent-sandbox-single-container.md)) | 0 hits in 20,000 tries with `--isolate net`, and 0 in 20,000 without it. The control outside nono got 256 hits in 630 tries. The older test got 3 in 20,000 on kernel 6.12.38, so 0 hits without `--isolate` does not prove that the race is gone. |
| A private address through the proxy | `200` when the address, or a name that resolves to it, is on the allowlist. `403` when it is not. So test 7 shows the allowlist, not a deny of private addresses. nono has no equal of `upstream_deny_cidrs`. |
| Token refresh | The token file changed during a session. A `file://` route stayed at `401`. A `cmd://` route (`cat`, `cache_ttl_secs: 5`) went from `401` to `200`. |
| Git over HTTPS, `inject_mode: basic_auth` | `git ls-remote` works. The refs of `git-receive-pack` gave `200`, also with no login and with a false login. Without nono, both gave `401`. So nono adds the credential to each request that matches the rules: the rules are the gate, not the phantom token. Nothing was pushed. |
| `configs/nono-agent.json` with this network part and `linux.isolate.network` | Starts. `node` `fetch` gave `200`. `claude -p` with a false token got the `401` of the Anthropic API, so the path works. |
| Two nono sessions at the same time | Both work. |
| Start time of `nono run -- true` | About 50 ms, with and without `--isolate net`. |

What the design costs:

| Fact | Effect |
|---|---|
| A process of uid `agent` outside nono reads `/run/secrets/GH_TOKEN`. It cannot read `environ`, `maps` or `mem` of the supervisor. | The shell, VS Code and Herdr can read each token file. Today only the uid of iron-proxy can. |
| A process outside nono has open egress. | Today the `internal: true` network stops it. |
| With the seccomp change, `unshare -Urn` works for each process in the container. Before, it failed. | More of the kernel is open to the container. |

Correction to section 5: the 0.84 schema has `tls_client_cert` and `tls_client_key` on a credential route. So nono can send a client certificate from a file. It cannot get an X.509-SVID from the Workload API.

## 10. The full policy in nono

Measured on 2026-12-25, with the same containers as section 9. A script converted all of `policy/agent.yaml` to `allow_domain`: 88 domains, 10 of them with method and path rules. The profile was `configs/nono-agent.json` plus this network part and `linux.isolate.network`. All rows are [measured].

| Test | Result |
|---|---|
| Methods on `api.github.com` | `GET` on each repository, and `POST` and `PATCH` on the issues and pulls of this repository, go to GitHub. nono gives `403` to a merge (`PUT`), `DELETE`, a file write, GraphQL, a gist and an issue in another repository. |
| `git push` | A clone, a commit with the hooks, a push of a new branch and its deletion work. The token came from `cmd://` with `inject_mode: basic_auth`. For another repository, `POST .../git-receive-pack` gets `403` from nono. |
| Claude Code with the real token | A `claude -p` session works, with the Bash tool. In the session, `git` works and a direct connection fails. |
| MCP servers | GitHub, drawio and the Flux schema catalog connect (`qwen mcp list`). Terraform answers a tool call in Claude Code. The Kubernetes server starts. The AWS server stayed at `pending`, with no AWS credentials. |
| Qwen Code | The call gets to the API, which answers `401 Invalid API-key`. The live iron-proxy gets the same answer, so the stored key is not valid. |
| k3s, with a mock API server and a private CA | `tls_ca` and the token injection work. **Trap:** the domain `kubernetes` with rules does not cover port 6443, and `DELETE` and `POST` got `200`. With the domain `kubernetes:6443`, they get `403`. The other ports stay open (section 12). |
| AWS, with false keys | nono signs again. **Trap:** a key in the environment of nono wins over `aws_auth.profile`. nono signed with the placeholder of `compose.yaml`. With no key in the environment of nono, it used the profile. |
| Herdr | It starts, with the default seccomp profile and with the change. |
| Read of the profile by the agent | `/run/sandbox/configs` and `/opt`: the agent can read it. `/etc/nono`: it cannot. It cannot write in any of them. |
| `NONO_CAP_FILE` | nono gives the agent this file in `/tmp`. It lists the paths, the allowed domains and the endpoint rules. So a move of the profile does not hide the policy. The agent can also write this file. A rewrite of it opened nothing: the token file, an unlisted domain, a direct connection and a merge stayed blocked. |

## 11. Command and call blocking

Measured on 2026-12-25 with nono 0.84.0, the same containers and `configs/nono-agent.json` plus the network part. Docs: `docs/cli/features/dangerous-command-blocking.mdx` and `tool-sandbox.mdx` at `v0.84.0`. The dangerous calls used a local Git repository, no cluster and false AWS keys.

**Command rules stop a mistake. They are not a boundary.** The rules on the network calls are the boundary, because the proxy sees each call, with any tool.

| Test | Result |
|---|---|
| The default list (`rm`, `chmod`, `npm` and more) with no `command_policies` | Applies to the start command only. A child of the agent runs `rm`. [measured] [doc] |
| `command_policies` with `rm: {from: {session: "deny"}}` | Blocks `rm`, `/usr/bin/rm`, a changed `PATH`, `env rm`, `xargs rm` and a symlink. Claude Code gets the deny message in its Bash tool. |
| The same rule, other ways to delete | Not blocked: a copy of `rm` in the work folder, `ld.so /usr/bin/rm`, `unlink`, `find -delete`, Python `os.remove`, `git clean`. |
| Argument rules (`invocation_policy`, `contains`) | Block `git push --force`, `git push -f`, `git -C . push --force`, `kubectl delete`, `terraform destroy`, `terraform apply -destroy`, and the full path of each tool. |
| The same rules, other forms | Not blocked: `git push origin +HEAD:main`, `--force-with-lease`, and a Git alias. `contains` compares full arguments. |
| AWS `endpoint_policy` with `default: deny` and `operations: ["Describe*", "Get*", "List*"]` | `describe-instances` goes to AWS. nono gives `403` to `terminate-instances`, `delete-volume` and `run-instances`. |
| S3 with a deny rule for the method `DELETE` | `403` from nono. |

Traps:

- One entry in `command_policies.commands` also turns on the full default list for each child. List the everyday commands (`cp`, `mv`, `chmod`, `npm`, `pip`, `kill` and more) in `commands.allow`.
- nono does not run an executable that the group can write. Python in the agent image has mode `775`, so `python3` and `uv` fail. `chmod -R g-w /opt/mise/installs/python` corrects it.
- nono runs only executables from `PATH`, `executable_dirs` and the work folder. Add `/run/sandbox/configs/claude-hooks` to `executable_dirs`, or the Claude hooks fail.
- A command with argument rules runs in its own sandbox and does not get the credentials of the session. With the rule on `git`, a push to GitHub failed: "Authentication failed". Such a command needs its own credential route. This was not tested.
- `ec2` needs `aws_auth.service: "ec2"`. Without it, nono skips the route with a warning.
- The start time went from 56 ms to 85 ms.

## 12. The target profile, tested as a whole

Measured on 2026-12-25 with [agent-profile.json](nono-native-spike/agent-profile.json), nono 0.84.0 and the agent image. This profile holds the decisions of the owner. The proxy rules are the limit. The command rules are an extra layer. The credentials come from a service on a Unix socket. The AWS keys and the k3s API were false. The service was a small stand-in in the test container, not a service on the host.

| Test | Result |
|---|---|
| Claude Code with the real token | A session works, with Bash, `git` and a Terraform MCP call. The Kubernetes server connects. The AWS server stays at `pending`. |
| GitHub, drawio and Flux MCP servers | Connected |
| `git push --dry-run`, Python, the Claude hooks | Work |
| k3s: get, delete, create | Pass. A path outside the API paths gets `403`. |
| EKS host: `DELETE`, `POST` | `403` from nono. A `GET` passes the rules. The host was not real. |
| AWS reads (EC2, STS, S3) | nono signs them with the key of the service |
| EC2 terminate, S3 delete | `403` from nono |
| `rm`, `terraform destroy`, `apply -destroy`, `state rm` | Blocked by the command rules |
| Direct connection, SSH port of `github.com` | Blocked |
| Herdr and `curl` to the socket, outside nono | Work |

Traps:

- An S3 bucket host needs its own route with the region in `upstream`, `aws_auth.region` and `aws_auth.service: "s3"`. The form `https://*.s3.*.amazonaws.com` did not open the bucket hosts. A domain rule with no route sends the request with the placeholder key.
- `command_policies` needs `/usr/lib/git-core` in `executable_dirs`, or `git` fails with "cannot exec 'remote-https'". It also needs `/run/sandbox/configs/git-hooks`, or a commit fails with "cannot exec" for the `pre-commit` hook.
- `kubectl` has no command rule. nono cannot see the cluster in the arguments. The proxy rule for each host does that.
- An agent with `cluster-admin` on k3s can start a pod. That pod has its own network, so it does not use the nono proxy. [inference]

### Credentials from a socket

`credential_capture` runs `curl --unix-socket /run/cred/broker.sock http://b/<name>` in the supervisor, outside the sandbox. nono keeps the value in memory and adds it to the request.

| Test, with dummy secrets | Result |
|---|---|
| Time for one request | 33 to 35 ms with a call to the service, 7 to 14 ms from the cache |
| A new secret from the service | nono uses it after `cache_ttl_secs` |
| The service fails or is slow | The agent gets `503`. nono does not use an old value. |
| Secret on the disk of the container | None, during and after the session |
| The agent opens the socket, with `af_unix_mediation` only | Blocked, but a race got the secret in 20 of 78 tries |
| The same race with `linux.isolate.mounts` and `extra_masks: ["/run/cred"]` | 0 in 3,000 tries |
| The agent tries `umount`, new namespaces, `nsenter` and `/proc/<parent>/root` | All fail |

- The mask needs more system calls in the seccomp profile: `mount`, `umount`, `umount2`, `fsopen`, `fsconfig`, `fsmount`, `fspick`, `move_mount`, `open_tree`, `open_tree_attr`, `mount_setattr` and `pivot_root`. This list works. A shorter list was not tested.
- The agent can see that the mask exists, in its mount list and in `NONO_CAP_FILE`. It cannot see the socket.
- `cache_ttl_secs: 0` stops the reuse of a value. nono keeps each value in memory until the session ends. [src]
- A process outside nono with the uid of the agent can use the socket. The owner accepts this for the shell and VS Code.

### Ports

- nono ignores the port in `allow_domain`. With `kubernetes:6443`, ports 8080, 8443 and 9100 of that host also answered. The rules and the token apply to port 6443 only.
- An allowed domain is open on each port: `CONNECT github.com:22` got the SSH banner. `deny_domain: ["github.com:22"]` blocks it. nono refuses `*:22`.
- `connect_port`, `open_port` and `listen_port` do not work with `linux.isolate.network`. They control direct connections only.
- For the k3s host, `ufw` on the host blocks the other ports. A container got a timeout on a test port of the host, and the host got `200`.

## 13. The shared clone is a way around nono

Measured on 2026-12-25 with the target profile and a dummy token. The agent and the shell of the user share one clone. The agent writes a git config that starts a program. Then `git status` runs outside nono, in the shell.

| Test | Result |
|---|---|
| `core.fsmonitor` in `.git/config`, then `git status` in the shell | The program ran outside nono. It got the token from the socket and had a direct network connection. |
| The same, with `core.fsmonitor=false` in the environment of the shell | Stopped. A `filter` driver in `.git/config` still ran the program. |
| `filesystem.deny` on `.git/config` | nono refuses to start: "Landlock deny-overlap is not enforceable on Linux" |
| `extra_masks` on `.git/config` | The agent cannot write the file. But git fails for the agent: "unknown error occurred while reading the configuration files". |
| Ways around the mask: a new `.git` folder, a new repository in a subfolder, a changed `.git` file of a worktree | Each one ran the program in the shell |
| `git` of the shell in nono, through a wrapper | The program ran with no token and no network. `git status`: 126 ms, not 1 ms. |
| A second clone for the agent, outside the clone of the user | The agent cannot read or write the clone of the user. `git fetch` and `git switch` ran nothing. |

- So the mount mask of section 12 stops only the agent itself. It does not stop a program that the agent plants for the tools of the user.
- Herdr: a pane in the folder of the planted config ran nothing in 14 seconds. VS Code was not tested.
- `man git`, SECURITY: "it is not safe to run Git commands in a .git directory (or the working tree that surrounds it) when that .git directory itself comes from an untrusted source." [doc]
- git is one example. Other files that the user or VS Code runs from the clone can have the same effect. [inference]
- nono on the host has the same problem. There, the program runs as the host user. [inference]
- Decision: the proxy stays outside the devcontainer, in its own container ([ADR 0004](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr/0004-keep-two-containers.md)). [ADR 0007](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr/0007-nono-proxy-on-the-host.md) put it on the host. The owner rejected it (section 15).

## 14. `nono proxy` outside the devcontainer

Measured on 2026-12-25. A container in the place of the host ran `nono proxy` with the credentials (`cmd://`), a fixed CA and a password. A copy of the devcontainer was on an internal network, with the default seccomp profile of Docker and the live `configs/nono-agent.json` for the agent.

| Test | Shell | Agent in nono |
|---|---|---|
| GitHub call that needs the real token, with a placeholder | `200` | `200` |
| GitHub `DELETE`, and a merge | `403` | `403` |
| A host that is not in the allowlist, and a direct connection | Blocked | Blocked |
| `git ls-remote` and `git push --dry-run` | Work | Work |
| `claude -p` with the real token, with a `git` command | Not tested | Works |

- The planted git config of section 13: the program ran in the shell, with no real token and no direct network. An unlisted host and a merge got `403`.
- A wrong proxy password gets `407`.
- `git` needs `GIT_HTTP_PROXY_AUTHMETHOD=basic`. Without it, a chained nono proxy gave "Proxy CONNECT aborted".
- The output of the proxy had the denied requests only. No log of the allowed requests was seen.
- The docs give this use: "workloads that provide their own OS-level isolation, such as Docker containers". `cmd://` routes work "exactly as they do under `nono run`". [doc] `networking.mdx`, "Standalone Proxy"
- `--no-auth` is refused on an address that is not loopback. `--proxy-ca-cert` needs an ECDSA P-256 key. [doc]
- The nono docs name the problem of section 13 "Host-Side Persistence Risk": nono "has no way to intervene there". [doc] `security-model.mdx`

## 15. The proxy stays in its container

Run on the host on 2026-12-25. Result: the owner keeps iron-proxy in its own container ([ADR 0004](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr/0004-keep-two-containers.md)). `nono proxy` on the host is slower and needs a long AWS list. iron-proxy on the host is as fast as in the container. But the proxy then runs as the host user, and only `ufw` keeps the agent from the other host ports. Both designs remove containers. Neither adds protection against the planted git config of section 13. iron-proxy in its container already gives that program placeholders only, and no direct way out.

The test commands: The same 46 commands went through each pair of proxies. The commands cover git, the GitHub API, npm, uv, mise, `crane`, `helm`, `terraform init`, the MCP servers, Claude Code and the AWS CLI with false keys.

**`nono proxy` 0.84.0 on the host** passes the security tests, but it loses to iron-proxy 0.61.0 on these points:

| Point | nono 0.84.0 | iron-proxy 0.61.0 |
|---|---|---|
| `git ls-remote` on GitHub, median | 1.2 s | 0.7 s |
| GitHub API call, median | 0.61 s | 0.49 s |
| AWS | One route for each service, about 140 names | One rule, `*.amazonaws.com` |

nono opens a new connection to the host for each checked request. HTTP/2 did not change the times. Two notes on this run: some rows ran one time only, and the iron-proxy was the live one under load.

**iron-proxy 0.65.0 on the host**, as a systemd user service, against iron-proxy 0.61.0 in its container. Both were test copies. The order alternated, with 5 to 15 runs of each timed row:

| Row | Host service | Container |
|---|---|---|
| GitHub API call, median | 607 ms | 610 ms |
| `git ls-remote`, median | 788 ms | 794 ms |
| `claude -p`, median | 1.78 s | 1.78 s |
| Shallow clone, 5 runs | 2.0 to 2.6 s | 1.6 to 3.5 s |
| 400 requests at the same time | 400 × `200` | 400 × `200` |

- All rows gave the same result, with one exception. The Kubernetes MCP server got an error at once from the host service, and no answer in 45 s from the container. No k3s ran.
- The binary of release 0.61.0 has the same SHA-256 as the binary in the Docker image.
- The key `ports` of a rule is new in 0.65.0 (PR #343, "support rule ports"). 0.61.0 ignores the port: it accepts `CONNECT kubernetes:16080`. On the host this matters, because `ufw` does not filter the loopback. With `ports: [6443]`, each other port gets `403`. [primary] `internal/hostmatch/rule.go` at `v0.65.0`
- `LoadCredentialEncrypted=` works in a user unit with `ProtectSystem=strict`. `RuntimeDirectory=` is empty after `kill -9`. The service answers again in 6 s, with the same CA.
- An image pull from ECR works through neither proxy. nono gives no connection. iron-proxy 0.65.0 gives `400 missing_sigv4`, because the registry login is not a SigV4 signature.
- `mise exec` in the unit needs a cache that it can write: `MISE_CACHE_DIR=/tmp/mise`.
- A container on an internal network gets no answer from the host address of the bridge until `ufw` allows the port.

## Not checked

- `https://nono.sh/llms.txt` gave 404. The docs came from the same `.mdx` files in the GitHub repo at the tag `v0.84.0`. No host was blocked.
- The hybrid spike in the Answer section did not run. The spike of section 9 tests a different design, with no iron-proxy.
- A proxy service on the host with the real Bitwarden project and the `ufw` rule.
- AWS with real credentials, the AWS MCP server, the real k3s API, Qwen Code with a valid key, `crane` to ghcr.io, and a long interactive Claude session.
- Whether `--upstream-proxy` works with `--isolate net` in one session. The docs do not list it as a rejected combination.
- Whether `nono proxy` has a reload or management API like iron-proxy `management.listen`.
- Whether agentgateway can accept a JWT-SVID as a bearer token for the `source.spiffeId` policy.
- VS Code in a container with the custom seccomp profile.
