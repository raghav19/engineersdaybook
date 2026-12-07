# Open read egress for the agent sandbox: which layer owns each risk

Question: The agent must read any public web page with `GET` and `HEAD`. Which layer owns the control for each risk of open read egress? What must the sandbox add, and what stays out of scope?

Sources: `.devcontainer/` at commit `d0c1c53` (policy, 2026-11-27), iron-proxy `v0.61.0` (the version that `compose.yaml` pins), Claude Code docs, OWASP and Simon Willison. Research date: 2026-11-28.
Related: [agent-sandbox-single-container](agent-sandbox-single-container.md): one container instead of agent and iron-proxy was tested and rejected (2026-12-07).

Evidence tags:

- **[repo]**: a file in this repo.
- **[primary]**: I read the source page or the source code. The URL is given.
- **[search]**: a WebSearch summary only. The proxy blocks the host. Read the page before you publish.
- **[inference]**: my own conclusion. No source says it.

## Verdict

The user is right for four of the seven risks. One risk is the sandbox's job, and the sandbox must add one control for it. One risk is new, and no layer can own it. The sandbox must also check one item before it opens egress.

The minimum that the sandbox must add:

1. **One read rule for every host.** Add `{host: "*", methods: [CONNECT, GET, HEAD]}` to `rules` in `policy/agent.yaml`. Do not put `*` in `domains`, because a `domains` entry allows every method. In v0.61.0, a bare `*` matches any host. [primary]
2. **A full upstream deny list.** Set `proxy.upstream_deny_cidrs` to the loopback, link-local, private (RFC 1918), CGNAT and IPv6 ULA ranges. An explicit list replaces the default, so list the IMDS and loopback ranges again. Today the proxy denies only IMDS and loopback. [primary]
3. **One test before you enable the rule.** Send a WebSocket upgrade through the `GET` rule. iron-proxy proxies WebSocket upgrades natively, and an upgrade starts as a `GET`. If the proxy allows the upgrade, the read rule is a two-way channel. [primary] for the feature, [inference] for the risk.

Do not change these:

- **The secret rules.** Each `secrets` entry names exact hosts. A placeholder that the agent sends to another host stays a placeholder. [repo] [primary]
- **The wall and the missing DNS route.** They already contain a download and block DNS tunnelling from the agent. [repo]

This risk is new, and no layer owns it: **data in a GET URL.** Any data that the agent can read can leave in a query string. The client does not gate `curl` here, because managed settings allow `Bash` with no prompt. [repo] Willison says that the only reliable fix is to remove one leg of the trifecta. [search] With open reads, the network leg is open. So the only remaining control is what the sandbox holds. You must accept this risk. Write it in the "What is out of scope" table of the README.

Out of scope, with the owner:

| Risk | Owner |
|---|---|
| Prompt injection in page text | The model and the client. The sandbox limits only the damage. |
| Harmful writes through allowed tools | Credential scope and branch protection. The MCP gateway owns tool arguments. You review the diffs. |
| Malicious downloads: is the file safe? | You and the client. The wall contains the run, and that part is already in scope. |
| Data in a GET URL | You. You accept the risk, and you keep private data out of the sandbox. |

## Findings: the sandbox today

| Claim | Source |
|---|---|
| The agent is on an internal network. Its only route is the proxy at `10.200.0.2:18080`. | [repo] `.devcontainer/compose.yaml:6-16,139,177-181` |
| The proxy is also on the Compose network `default`. That network is a normal bridge with a route to the host and the LAN. | [repo] `compose.yaml:136-139`. The route is [inference]. |
| gVisor cannot use the DNS of Docker. A tool that ignores `HTTPS_PROXY` gets `network unreachable`. | [repo] `.devcontainer/docs/security-controls.md:17-18` |
| The DNS listener of the proxy is on the loopback, so the agent cannot reach it. | [repo] `.devcontainer/policy/agent.yaml:5-8` |
| The proxy ends TLS with its own CA. It checks the host at `CONNECT`, then the method and the path. | [repo] `.devcontainer/docs/flows.md:133` |
| A host in `domains` takes every method and every path. A host in `rules` takes only the listed methods and paths. | [repo] `flows.md:133` |
| The agent holds placeholders. The proxy swaps each one only for the hosts in the `rules` of its secret. | [repo] `agent.yaml:114-138`, `compose.yaml:172-175` |
| The proxy does not limit the GitHub MCP tools. It opens only `/mcp` on `api.githubcopilot.com`. | [repo] `agent.yaml:111-113` |
| Managed settings allow `Bash` with no prompt. The default mode is `acceptEdits`. | [repo] `.devcontainer/configs/managed-settings.json:3,13` |
| Managed settings deny merge, file removal, repo creation, fork and pushes to `main`. | [repo] `managed-settings.json:15-25` |
| The README already lists prompt injection, MCP writes, writes to `main`, token scope, bad code and "data leaves through a listed host" as out of scope. | [repo] `.devcontainer/README.md:56-67` |
| The devcontainer does not route MCP calls through agentgateway. The part-3 gateway is a separate design. | [repo] `managed-settings.json:58-75`, `code/mcp-sandbox/part-3-mcp-guardrails/README.md:42-72` |

## Findings: iron-proxy v0.61.0

| Claim | Source |
|---|---|
| `MatchGlob`: "`*` matches any host." The allowlist and the secrets transform share this matcher. | [primary] https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/hostmatch/hostmatch.go |
| A rule with methods limits the methods. A rule with no methods, or with `*`, allows all methods. | [primary] https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/hostmatch/rule.go |
| Flat `domains` entries compile to rules with no method or path limit. | [primary] https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/transform/allowlist/allowlist.go |
| "Even when a host is allowed, the proxy refuses to dial it if its resolved address falls inside a denied CIDR." | [primary] https://github.com/ironsh/iron-proxy/blob/v0.61.0/README.md |
| The default deny list is the cloud metadata addresses, `127.0.0.0/8` and `::1/128`. | [primary] https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/dnsguard/dnsguard.go |
| An explicit `upstream_deny_cidrs` replaces the default. An empty list turns the guard off. | [primary] https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/config/config.go (lines 113-116, 296-299) |
| "WebSocket upgrades and Server-Sent Events are proxied natively." | [primary] README, "What iron-proxy does" |
| For `CONNECT` and SOCKS5, the proxy checks a synthetic `CONNECT` against the allowlist and the secrets. | [primary] README, "Tunnel listener" |
| `require_tls: true` on a secret rule keeps the real secret off plain HTTP. The default is `false`. | [primary] README, "Secrets" |
| iron-proxy has an MCP policy: a default-deny tool allowlist with argument checks, and `tools/list` filtering. Resources and prompts are not enforced. | [primary] README, "MCP policy" |
| iron-proxy has an LLM `judge` transform. It can only reject. | [primary] README, "Judge" |

## Findings per risk

### 1. Data exfiltration in a GET URL or query string

| Item | Finding | Source |
|---|---|---|
| Owner | Nobody can own it after you open reads. You accept it. The workspace and the key holder limit what can leave. | [inference] |
| The sandbox should | Keep real tokens out of the sandbox. Keep the private data in the sandbox small. Keep the audit log. | [repo] `README.md:52`, `security-controls.md:24` |
| The sandbox should not | Inspect URLs for secrets or encoded data. Willison says that a filter that catches 95% of attacks is "a failing grade". | [search] https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/ |
| Evidence | Any HTTP request can carry stolen data: an API call, an image load or a link. | [search] Willison, 2025-06-16 |
| Evidence | "The only way to reliably prevent that class of attacks is to cut off one of the three legs." The easiest leg to remove is the exfiltration vector. | [search] https://simonwillison.net/2025/Sep/26/how-to-stop-ais-lethal-trifecta/ |
| Evidence | Claude Code: a Bash deny rule matches the command as written. For network enforcement, the docs point to sandbox network isolation. | [primary] https://code.claude.com/docs/en/security |
| Evidence | Claude Code: allowing broad domains "can create paths for data exfiltration". | [primary] https://code.claude.com/docs/en/sandboxing (Security limitations) |
| Evidence | Anthropic: "Without network isolation, a compromised agent could exfiltrate sensitive files like SSH keys." | [search] https://www.anthropic.com/engineering/claude-code-sandboxing. A GitHub mirror shows the same text. |
| Gap | In this sandbox, the client does not gate `curl`, because managed settings allow `Bash`. | [repo] `managed-settings.json:13` |

### 2. Prompt injection from page text that the agent reads

| Item | Finding | Source |
|---|---|---|
| Owner | The model and the client. | [repo] `README.md:62`. [primary] OWASP LLM01 |
| The sandbox should | Limit the damage: the wall, the placeholders and the write rules. | [repo] `README.md:30-35` |
| The sandbox should not | Filter page content at the proxy. Do not use the iron-proxy `judge` as an injection filter. | [inference] |
| Evidence | OWASP LLM01 names websites as a source of indirect prompt injection. "It is unclear if there are fool-proof methods of prevention." | [primary] https://github.com/OWASP/www-project-top-10-for-large-language-model-applications/blob/main/2_0_vulns/LLM01_PromptInjection.md |
| Evidence | LLM01 mitigations: least privilege, human approval for high-risk actions, and marking untrusted content. | [primary] LLM01, same URL |
| Evidence | For most WebFetch calls, a separate model call reads the page. Claude gets that answer, not the raw page. | [primary] https://code.claude.com/docs/en/security, https://code.claude.com/docs/en/tools-reference |
| Evidence | Claude Code: "no system is completely immune to all attacks." Use VMs, "especially when interacting with external web services". | [primary] https://code.claude.com/docs/en/security |
| Gap | `curl` returns the raw page, with no summary step. | [primary] tools-reference ("For the raw page, ask it to run `curl`") |

### 3. Malicious downloads (scripts, binaries)

| Item | Finding | Source |
|---|---|---|
| Owner | Two owners. The wall contains a file that runs. You and the client decide if a file runs. | [repo] `README.md:49`. [primary] Claude Code security |
| The sandbox should | Keep the wall: gVisor, a read-only root file system, no capabilities, `no-new-privileges`, placeholders only. | [repo] `compose.yaml:145-153` |
| The sandbox should not | Scan or block file types at the proxy. | [inference] |
| Evidence | Downloads already work today from `*.githubusercontent.com`, `pypi.org`, `registry.npmjs.org` and other hosts. Open reads add more sources, not a new kind of risk. | [repo] `agent.yaml:41-52,98` |
| Evidence | "You're responsible for reviewing proposed code and commands for safety before approval." | [primary] https://code.claude.com/docs/en/security |
| Evidence | OWASP LLM06 says: avoid open-ended extensions such as shell access or a tool that reads any URL. | [primary] https://github.com/OWASP/www-project-top-10-for-large-language-model-applications/blob/main/2_0_vulns/LLM06_ExcessiveAgency.md |
| Gap | Managed settings allow `Bash`, so a download can run with no prompt. | [repo] `managed-settings.json:13` |

### 4. SSRF to the LAN, the host or cloud metadata

| Item | Finding | Source |
|---|---|---|
| Owner | The sandbox: the network gate. | [primary] Claude Code sandboxing, iron-proxy README |
| The sandbox should | Set `upstream_deny_cidrs` to all loopback, link-local, private, CGNAT and ULA ranges. Include the IMDS addresses again. | [primary] iron-proxy `config.go`, `dnsguard.go` |
| The sandbox should not | Depend on the model or on WebFetch to refuse local hosts. `curl` has no such check. | [primary] tools-reference ("WebFetch refuses `localhost`") |
| Evidence | Today, only listed public hosts pass, so the proxy stops SSRF. A `*` rule opens it. `*` also matches an IP literal such as `192.168.1.1`. | [primary] `hostmatch.go` (`MatchGlob`, `Matches`) |
| Evidence | The default deny list covers IMDS and loopback only. It does not cover RFC 1918. | [primary] `dnsguard.go` |
| Evidence | The Claude Code sandbox proxy refuses a hostname that resolves only to local addresses, for example `169.254.169.254`. | [primary] https://code.claude.com/docs/en/sandboxing ("Hostnames that resolve to local addresses") |
| Evidence | The agent network has no route to the host (`inhibit_ipv4`). The proxy network `default` has one. | [repo] `compose.yaml:10-12,136-139`. [inference] for `default` |

### 5. Token leakage to an unlisted host

| Item | Finding | Source |
|---|---|---|
| Owner | The sandbox: the key holder. This control is already in place. | [repo] `README.md:52`, `agent.yaml:114-138` |
| The sandbox should | Keep each secret rule on exact hosts. Never put `*` in a secret rule. Add `require_tls: true` to each secret rule. | [primary] iron-proxy README, "Secrets" |
| The sandbox should not | Hide placeholders from the agent. A placeholder has no value outside the proxy. | [primary] iron-proxy README, "What iron-proxy does" |
| Evidence | The secrets transform uses the same host matcher. A placeholder sent to an unlisted host is not swapped. | [primary] `hostmatch.go` header comment |
| Gap | `require_tls` is not set today. A plain-HTTP request to `github.com` can get the real token. This gap exists with or without open reads. | [repo] `agent.yaml:118-123`. [primary] README, "Keeping secrets off plain HTTP" |

### 6. DNS tunnelling

| Item | Finding | Source |
|---|---|---|
| Owner | The sandbox: the network gate. This control is already in place. | [repo] `security-controls.md:17-18`, `agent.yaml:5-8` |
| The sandbox should | Keep the agent without a resolver. Keep the DNS listener of the proxy on the loopback. | [repo] `agent.yaml:6-8` |
| The sandbox should not | Inspect DNS queries. With open reads, the proxy resolves each host name that the agent sends, so a name can carry data. But a `GET` URL carries more data, so DNS adds no new channel. | [inference] |

### 7. Harmful writes through tools that are already allowed

| Item | Finding | Source |
|---|---|---|
| Owner | Credential scope and branch protection. The MCP gateway owns MCP tool arguments. You review the diffs and the research notes. | [repo] `README.md:63-66`. [primary] OWASP LLM06 |
| The sandbox should | Keep the method and path rules for `github.com`, `api.github.com` and `ghcr.io`. Keep the read rule separate from the write rules. | [repo] `agent.yaml:89-113` |
| The sandbox should not | Act as the MCP policy point. iron-proxy can do it, but the repo design gives the job to the gateway. | [primary] iron-proxy README, "MCP policy". [repo] part-3 README |
| Evidence | Open reads do not change write risk. The `*` rule allows only `CONNECT`, `GET` and `HEAD`. Rules add access, so a read rule does not open a write. | [primary] `allowlist.go` (any matching rule allows) |
| Evidence | OWASP LLM06 "Complete mediation": enforce authorization in downstream systems, not in the LLM. | [primary] LLM06 |
| Evidence | OWASP LLM06: minimize extension permissions. Act as the user with a narrow scope. | [primary] LLM06 |
| Evidence | The OWASP MCP Top 10 lists MCP02 "Privilege Escalation via Scope Creep" and MCP07 "Insufficient Authentication & Authorization". | [primary] https://owasp.org/www-project-mcp-top-10/ |
| Evidence | The Claude Code cloud proxy leaves branch control to the branch protection rules on GitHub. | [primary] https://code.claude.com/docs/en/security ("Push restrictions") |
| Gap | Some `domains` entries, for example `*.substack.com`, already allow `POST`. This is a write path that exists today. | [repo] `agent.yaml:86` |

## Gaps and conflicts

- **WebSocket on a GET rule.** I did not test if a `GET` rule allows a WebSocket upgrade. The README says that the proxy supports upgrades. It does not say if method rules stop them. Test this before you open reads. UNVERIFIED
- **Willison and Anthropic.** The proxy blocks `simonwillison.net` and `anthropic.com`. Their quotes come from WebSearch summaries. The Anthropic quote also matches a GitHub mirror (`RobGruhl/anthropic-docs-mirror`), which is not a primary source. [search]
- **OWASP MCP06 name.** The OWASP page calls MCP06 "Prompt Injection via Contextual Payloads". The part-3 README calls it "Intent Flow Subversion". The OWASP page shows no version date.
- **iron-proxy query scan.** The README says that `match_query` is `false` by default. It also says "Query parameters are always scanned." The README does not resolve this. It does not matter here, because the host rule limits the swap.
- **Route from `default` to the LAN.** I did not test it. A Docker bridge that is not internal usually has NAT to the host network. [inference]
- **Other credentials in `sandbox-home`.** I did not check the volume for real credentials, for example a login file. Open reads would expose any real credential that it holds.
- **OWASP LLM06 and open reads.** OWASP lists a tool that reads any URL as an open-ended extension to avoid. This conflicts with the goal of open reads. The goal is a conscious trade-off.
- **Docs date.** The Claude Code docs have no page date. I read them on 2026-11-28.

## Sources

- iron-proxy v0.61.0: [README](https://github.com/ironsh/iron-proxy/blob/v0.61.0/README.md), [`hostmatch.go`](https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/hostmatch/hostmatch.go), [`rule.go`](https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/hostmatch/rule.go), [`allowlist.go`](https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/transform/allowlist/allowlist.go), [`config.go`](https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/config/config.go), [`dnsguard.go`](https://github.com/ironsh/iron-proxy/blob/v0.61.0/internal/dnsguard/dnsguard.go) [primary]
- Claude Code docs: [Security](https://code.claude.com/docs/en/security), [Sandboxing](https://code.claude.com/docs/en/sandboxing), [Tools reference](https://code.claude.com/docs/en/tools-reference) [primary]
- OWASP: [LLM01:2025 Prompt Injection](https://github.com/OWASP/www-project-top-10-for-large-language-model-applications/blob/main/2_0_vulns/LLM01_PromptInjection.md), [LLM06:2025 Excessive Agency](https://github.com/OWASP/www-project-top-10-for-large-language-model-applications/blob/main/2_0_vulns/LLM06_ExcessiveAgency.md), [MCP Top 10](https://owasp.org/www-project-mcp-top-10/) [primary]
- Simon Willison: [The lethal trifecta for AI agents](https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/) (2025-06-16), [How to stop AI's "lethal trifecta"](https://simonwillison.net/2025/Sep/26/how-to-stop-ais-lethal-trifecta/) (2025-09-26) [search]
- Anthropic: [Beyond permission prompts: making Claude Code more secure and autonomous](https://www.anthropic.com/engineering/claude-code-sandboxing) (D. Dworken, O. Weller-Davies) [search]
