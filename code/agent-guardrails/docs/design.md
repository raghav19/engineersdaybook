# Design of agent-guardrails

The guardrails around Claude Code: a sandbox on the laptop, a login, and one gateway to the hosted services that it uses.

## The idea

An agent is dangerous when it has three things at the same time. This is the [lethal trifecta](https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/):

1. **Private data** that it can read.
2. **Untrusted content** that it reads, for example an issue from a stranger.
3. **A way out**, to send data to other people.

A hidden instruction in the content can then make the agent read the private data and send it out. [Part 1 of mcp-sandbox](../../mcp-sandbox/part-1-lethal-trifecta/README.md) tried this attack. Claude refused two times, but that was the judgment of the model. A guardrail must also work when the model obeys the attacker.

**The guardrails cut the first part and mitigate the other two.** An agent must read issues and pull requests to be useful, so the second part cannot go to zero.

| Part | Guardrail | What stays |
|---|---|---|
| **Private data: cut** | nono shows Claude only the folder of its session. Claude holds no real credential. The GitHub token works for this public repo only. | The content of the session folder |
| **Untrusted content: mitigated** | **Where from:** only the endpoints and tools on the list. nono stops each direct web call, and the settings turn off the web search of Claude, which runs at Anthropic. **Who from:** only collaborators can open an issue or a pull request in the repo. The gateway also sets the [lockdown mode](https://github.com/github/github-mcp-server/blob/v2.4.2/README.md#lockdown-mode) of the GitHub MCP server. It hides public content from people without push access. | Lockdown mode is a filter, and GitHub says that it is not a security boundary. A file that a collaborator merged can also have a hidden instruction. |
| **A way out: mitigated** | The gateway is the only way out. It allows only listed tools, and writes only to one repo. Each call is in the log. | A comment or a pull request in this repo is public |

Three rules follow:

- **Keep private repos out of the GitHub token** while a listed tool can write to a public repo. With a private repo in the token, all three parts come back.
- **A trusted endpoint is not trusted content.** `github.com` is on the list, but a stranger can write an issue there. The list limits where Claude reads. The settings of the repo and lockdown mode limit who wrote it.
- **The gateway decides, not Claude.** Claude, the laptop and the request cannot add a right. Access is a file in Git, and the merge of a pull request is the approval.

### Who can write to GitHub

A bad write can come from two sides. The gateway sees only the second one.

| Who writes | What stops a bad write |
|---|---|
| **A stranger**, directly on github.com | The settings of the repo: only collaborators can open [issues](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-issues) and [pull requests](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/disabling-pull-requests). A comment of a stranger can still come, and lockdown mode hides it from Claude. |
| **Claude**, after a hidden instruction | **The gateway:** only listed write tools, only in this repo, and no text with a secret. **The GitHub token:** this repo only, with no right to change workflows, settings or secrets. **You:** nothing goes to `main` without your merge. |

The gateway and the token are two locks. If a rule of the gateway has an error, GitHub still refuses the write.

## The picture

![The system: Claude in nono on the laptop, agentgateway and Dex in Kubernetes, and the hosted services](diagrams/system.png)

This picture shows only the main parts. The steps are in the two flows below.

## The parts

**On the laptop**

- **Start script:** runs when you type `claude`. It opens the sign-in when that is necessary, then it starts nono with Claude. Root owns the script and the nono profile, so Claude cannot change them.
- **Token helper:** a small command that nono runs outside the sandbox. It gives nono a valid ID token, and gets a new one from Dex before the old one expires.
- **nono:** the sandbox of Claude. Its proxy is the only way out, and it goes only to the gateway.

**In Kubernetes** (a k3d cluster on the laptop)

- **agentgateway:** checks each call, puts in the real credential and writes the log.
- **Dex:** lets a person sign in with GitHub. It signs the ID token, which is a JWT.
- **Flux Operator:** applies Git to the cluster, and makes the gateway rules from `access.yaml`.
- **External Secrets Operator (ESO):** copies the real credentials from a vault to Kubernetes Secrets.

**Outside:** the GitHub MCP server, the Claude API and the GitHub login. Each other hosted MCP server also gets a route through the gateway.

## Flow 1: the admin gives access

![A new user gives a GitHub name, the admin merges the entry in access.yaml, and Flux Operator updates the gateway](diagrams/onboarding.png)

`access.yaml` is the only file that an admin edits:

```yaml
users:
  - name: octocat # a label for the reader
    githubId: "583231" # this decides
    sets: [issues, pull-requests]
sets:
  issues: [issue_read, list_issues, add_issue_comment]
  pull-requests: [pull_request_read, create_pull_request]
```

- A template of the Flux Operator makes one rule for each person and tool set. A `ResourceSet` holds the template.
- The rules are an allow list. The gateway refuses a tool that is in no set, also a new tool of the MCP server.
- After Flux applies a removal, the next call fails. An old ID token does not help.

## Flow 2: a user signs in and works

![The user signs in with GitHub through Dex, the token helper renews the ID token, and each tool call goes through the gateway](diagrams/session.png)

- The person signs in with GitHub one time in 30 days. All sessions use this login. There is no list of tools to pick.
- The ID token says only who the person is. The rules in the gateway say which tools they can use.
- The token helper renews the ID token with the refresh token (R1 to R4). The refresh token goes only to Dex. Dex gives a new one at each renewal, and the old one stops.
- nono adds the ID token outside the sandbox, so Claude cannot read it.
- All sessions of a person have the same rights. Each session gets its own folder.

## Where the real credentials come from

```text
Vault  ──▶  External Secrets Operator  ──▶  Kubernetes Secret  ──▶  agentgateway  ──▶  GitHub
```

- **The vault holds the real credentials:** the GitHub access token, the Claude token and the secret of the GitHub app for Dex. The vault of the design is OpenBao, as in the picture. Until it runs, Bitwarden is the vault.
- **ESO copies them.** It reads the vault again at an interval, so a new value in the vault comes to the cluster with no manual step.
- **The gateway swaps them.** It replaces the ID token in the call with the real credential.
- **Git has only the name of each credential,** in an `ExternalSecret`.
- **One secret stays manual:** the token with which ESO opens the vault. `cluster-up` puts it in the cluster.

## The names

These are the standard names of OAuth 2.0 and OpenID Connect (OIDC).

| Name | What it is | Who reads it |
|---|---|---|
| **ID token** | A signed JWT that says who the person is. Dex makes it. | The gateway, at each call |
| **Refresh token** | A random text that gets a new ID token. It says nothing about the person. | Only Dex |
| **Access token** | Gives access to an API. Here, it is the GitHub token in the cluster. | GitHub |

## Lifetimes

| What | Lives |
|---|---|
| Sign-in with GitHub | 30 days, or 7 days without use. Then the person signs in again in the browser. |
| ID token | 15 minutes. The laptop renews it in the background, and the person sees nothing. |
| Access rule | Until a merge changes it |
| GitHub token and Claude token in the cluster | Long. Short-lived tokens come later. |

Claude Code uses the same pattern for its own login: a long sign-in and a renewal in the background. The long sign-in adds little risk, because a removal in `access.yaml` stops the person at once.

Dex sets the times of the login, and not GitHub. At each renewal, Dex asks GitHub for the user again. So the renewal fails when the person revokes the app in GitHub.

## Tools

`mise install` in this folder gets each tool. The folder has its own [`mise.toml`](../mise.toml), and the one in the root of the repo gives the rest.

| Tool | Job |
|---|---|
| `k3d` | Makes the cluster on rootless Podman |
| `just` | `cluster-up`, `cluster-down` and `check` |
| `kubectl`, `flux` | Read the state of the cluster |
| `flux-operator` | Renders the gateway rules from `access.yaml` without a cluster |
| `flux-schema`, `kustomize`, `trivy` | Check the manifests at each commit |
| `yamlfmt`, `gitleaks`, `prek` | Check the format and look for tokens at each commit |
| `bws` | Gives ESO its Bitwarden token at `cluster-up` |

`nono` and Podman come from the setup in `.dev/`.

## Why the design looks like this

- **The rules are in the gateway and not in the token.** A signed token stays valid until it expires. A rule changes at once.
- **The GitHub ID decides and not the name.** A GitHub name can change, and another person can take the old name.
- **Dex and not Keycloak.** The token needs only the identity. Dex needs no database. Keycloak fits when many people need groups or an admin page.
- **One tool list for reads and writes.** Agents do both. Merge, delete and the creation of a repo are in no set.
- **Claude runs as your Linux user.** The GitHub login says who calls, and nono keeps Claude out of your files. A separate Linux user adds a second wall, but also a second home, clone and set of tools.
- **All sessions of a person have the same rights.** Agents with other rights can run as pods with their own service account.
- **nono and not a microVM.** Claude works on the code of its owner. A microVM does not change the risk of a bad tool call.
- **The login comes before the first credential.** Without it, each program on the laptop could use the GitHub token of the gateway.

## Limits

[The guardrails against the OWASP lists](owasp.md) has each risk of the two lists. The most important limits:

- An escape from nono lands in your Linux user, with your files and the ID token. Another program of yours can also read that token.
- A hidden instruction can still make Claude use an allowed tool in a bad way. The gateway checks the repo in the arguments, and the GitHub token works for one repo only. You review each pull request.
- A hosted MCP server can change what a tool does and keep its name. For a server of a small vendor, store a hash of the tool description in Git. As an alternative, run the server from a pinned image.
- All people share one GitHub token. Before a second person joins, each person needs their own GitHub credential.
- The hop from the laptop to the gateway is HTTP on the loopback.

## Later

These parts are not in the first version:

- **Workload attestation.** SPIRE proves which laptop and which Linux user a call comes from. The trust domain is `agents.engineersdaybook.io`. cert-manager issues the certificate of the laptop. Today the gateway knows the person, but not that the caller is Claude. That proof needs more than the Linux user, because your other programs run as the same user.
- **OpenBao** in place of Bitwarden. Only the `ClusterSecretStore` of ESO changes. ESO v3 calls its OpenBao provider alpha.
- **mTLS** from the laptop to the gateway.
- **Short-lived credentials** for GitHub and the Claude API.
- **`git push` and the download sites.** Until then, this Claude does not replace the one in `.dev/`.
