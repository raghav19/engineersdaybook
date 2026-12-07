# I built my own sandbox for coding agents

_Assume that an attacker fools the agent. Then limit what the agent can do._

## Post

Your coding agent has your repo, your tokens and a network connection. One poisoned issue or web page can make it use all three.

I built an agent sandbox to limit that damage. This post shows the problem, the model behind the design and the limits.

![How to design an agent sandbox: the six foundations](diagrams/concepts.png)

### This already happened

Four cases from 2025 and 2026 show the three abilities at work:

- **GitHub MCP, May 2025.** A poisoned issue in a public repo made an agent read private repos. The agent then put the data in a public pull request. [Invariant Labs](https://invariantlabs.ai/blog/mcp-github-vulnerability) found it. A GitHub maintainer [calls it](https://github.com/github/github-mcp-server/issues/844) a "lethal trifecta" risk, not a bug. In my sandbox, only the scope of the token limits this path. The proxy cannot see which repository an MCP call targets.
- **Amazon Q Developer, July 2025.** Version 1.84.0 of the extension carried malicious code. Reports say it told the AI agent to delete local files and AWS resources. A syntax error stopped it ([CVE-2025-8217](https://github.com/aws/aws-toolkit-vscode/security/advisories/GHSA-7g7f-ff96-5gcw)). In my sandbox, the agent works in a private clone and holds no real AWS credentials. No AWS API host is on the allowlist.
- **Nx s1ngularity, August 2025.** A malicious npm package prompted the AI tools on the machine to search for secrets. It sent the results to a new GitHub repo in the account of the victim ([advisory](https://github.com/nrwl/nx/security/advisories/GHSA-cxm3-wv7p-598c)). In my sandbox, the agent holds placeholders, and the proxy gives a `403` to a request that creates a repo. The builder runs `npm install` with no token.
- **Mini Shai-Hulud, April and May 2026.** A malicious npm package stole tokens and `~/.claude.json`. It also planted a Claude Code hook, so the malware runs again when someone opens the repo ([StepSecurity](https://www.stepsecurity.io/blog/a-mini-shai-hulud-has-appeared), [CISA](https://www.cisa.gov/news-events/alerts/2026/05/28/supply-chain-compromises-impact-nx-console-and-github-repositories)). In my sandbox, the builder has no token, and the agent holds placeholders only. I read the agent config files in each diff.

Checks inside the agent fail too. The Claude Code [security advisories](https://github.com/anthropics/claude-code/security/advisories) list three allowlist bugs that could leak data: CVE-2025-55284, CVE-2026-24052 and CVE-2026-54316. So my sandbox puts the gate in a separate container.

### How the sandbox limits each case

The table shows what each attack used and which foundation limits it. The last column shows what stays open.

| Case | What the attack used | What limits it in my sandbox | What stays open |
|---|---|---|---|
| GitHub MCP, May 2025 | A poisoned issue. The agent read private repos with its token and wrote the data to a public pull request. | The key holder: the agent holds a placeholder. The scope of the real token is the only limit on this path. | The proxy cannot see which repository an MCP call targets. Use a token for one repository. |
| Amazon Q Developer, July 2025 | Malicious code in the extension told the agent to delete local files and AWS resources. | The workspace: a private clone. The key holder: no real AWS credentials. The network gate: no AWS API host on the allowlist. | The agent can still change the files in its own clone. |
| Nx s1ngularity, August 2025 | A malicious npm package prompted the AI tools on the machine to search for secrets. It sent them to a new GitHub repo. | The key holder: the placeholders hold no secret. The network gate: the proxy gives a `403` to a request that creates a repo. The builder runs `npm install` with no token. | Any other public host takes a GET. Data from the clone can leave in a URL. |
| Mini Shai-Hulud, April and May 2026 | A malicious npm package stole tokens and `~/.claude.json`. It planted a Claude Code hook. | The key holder and the builder: no real token is in the box to steal. The saved state: you read the agent config files in each diff. | A pushed branch can carry a planted hook. You read the diff before you merge. |
| Claude Code allowlist bugs, 2025 and 2026 | Three CVEs (CVE-2025-55284, CVE-2026-24052 and CVE-2026-54316) let a check inside the agent leak data. | The network gate runs in a separate container. The agent cannot write its policy. | A bug in the proxy can expose the real tokens. |

Vendors and standards bodies now ask for the same control. [Claude Code](https://code.claude.com/docs/en/sandboxing), [Codex](https://developers.openai.com/codex/agent-approvals-security), [GitHub Copilot](https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-firewall), [Gemini CLI](https://github.com/google-gemini/gemini-cli/blob/main/docs/cli/sandbox.md) and [Docker](https://docs.docker.com/ai/sandboxes/security/) ship sandboxes. OWASP lists agent risks in its [Top 10 for Agentic Applications](https://genai.owasp.org/2025/12/09/owasp-top-10-for-agentic-applications-the-benchmark-for-agentic-security-in-the-age-of-autonomous-ai/). NIST started an [AI Agent Standards Initiative](https://www.nist.gov/news-events/news/2026/02/announcing-ai-agent-standards-initiative-interoperable-and-secure) in February 2026. Claude Code on the web [keeps credentials out of the sandbox](https://code.claude.com/docs/en/security), as mine does.

### The problem

Three things together make an agent risky:

1. It reads text that you did not write: web pages, issues, packages and code.
2. It reaches private data: your repo, your files and your tokens.
3. It can send data out: a `git push`, an API call or a web request.

### The model: six foundations

Assume that an attacker will fool the agent. Then limit what a fooled agent can do. Six foundations do this. Use them as a checklist when you build a sandbox. The picture at the top shows them.

For each foundation, I ask one question, name the threat that it limits and give my choice.

1. **The wall.** _Question:_ what holds the agent away from the host? _Threat:_ a fooled agent or a hostile package runs code on your machine. _My choice:_ Docker on gVisor, a user-space kernel. The agent calls gVisor and not the host kernel. The root file system is read-only. The container has no capabilities.
2. **The workspace.** _Question:_ what can the agent read and change? _Threat:_ the agent reads an untracked `.env` file, or it changes your checkout. _My choice:_ a private clone in a volume. The only mount from your checkout is the `.git` folder, and it is read-only. Each task has its own worktree and branch.
3. **The network gate.** _Question:_ where can data go? _Threat:_ a fooled agent sends your data out. _My choice:_ an internal Docker network with no route out. The only address that the agent reaches is the proxy. The proxy allows listed hosts, methods and paths.
4. **The key holder.** _Question:_ who holds the real tokens? _Threat:_ the agent leaks a token. _My choice:_ the agent holds placeholders. The proxy holds the real tokens and swaps them in. They come from Bitwarden Secrets Manager.
5. **The saved state.** _Question:_ what stays after a restart? _Threat:_ planted files that run again, such as a hook in `.claude/settings.json`. _My choice:_ one volume keeps the clone, the logins and the histories. I read the agent config files in each diff.
6. **You.** _Question:_ who decides? _Threat:_ an action that nobody reviews. _My choice:_ I approve the tool calls in Claude Code. The audit log of the proxy shows each request. One command stops the sandbox. A write to `main` needs a review on GitHub.

### Why I built my own

A ready-made sandbox makes these choices for you. A default is not a flaw. It serves most users. I wanted five properties as rules that I own and can read. You can use them to test any sandbox, including mine.

1. **No real token enters the box, on any path.** A swap that covers only some hosts, or a pass-through of TLS or OAuth, lets a real token in. In mine, the agent holds placeholders only and the builder holds nothing.
2. **Deny by default, with rules for method and path.** A host name alone is too coarse. A write to a wildcard host can reach the account of a stranger. In mine, a write to GitHub goes to one repo only.
3. **The agent sees a clone, not your working tree.** Untracked files such as `.env` and `*.pem` stay out. In mine, the clone holds only what is in git.
4. **The gate runs outside the agent process.** A check inside the agent can fail, as the three CVEs show. In mine, the proxy is a separate container with its own user and a policy that the agent cannot write.
5. **A build gets no token.** A build runs code from packages. In mine, the builder has no token and its own network and proxy.

### The devcontainer experience

You do not run Docker commands to use the sandbox. The [devcontainer CLI](https://containers.dev/) is the interface. Two commands cover the daily use:

```bash
devcontainer up --workspace-folder .
devcontainer exec --workspace-folder . herdr
```

The first command starts four containers: the agent, the builder and one proxy for each. The second command opens Herdr, a terminal workspace manager, in the agent.

One file, [`devcontainer.json`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/devcontainer.json), holds the setup. It names [`compose.yaml`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/compose.yaml) and the agent service. It also runs three hooks:

- **`initializeCommand`** runs [`init.sh`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/init.sh) on the host. It makes a new CA and fetches the tokens into a folder in RAM, before the proxy starts.
- **`onCreateCommand`** runs [`on-create.sh`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/lifecycle/on-create.sh) once in each new agent container. It clones the repo into the volume.
- **`postStartCommand`** runs `post-start.sh` after each start. It sets up the shell and tells the health check that the agent is ready.

The CLI has no stop command. `docker compose -p sandbox stop` stops the four containers.

The abstraction is the point. The wall, the network gate and the key holder are in `compose.yaml`, not in your habits.

### How a request leaves

![The agent sandbox, the builder and both proxies](diagrams/architecture.png)

The agent container is on an internal Docker network. The network has no route to the Internet or to the host. A tool reaches the outside only through `HTTPS_PROXY`, which names the agent proxy at a fixed IP. A tool that ignores the variable gets `network unreachable`.

The proxy ends TLS with its own CA. The agent trusts only this CA. Each new proxy gets a new CA. The proxy checks the host, the method and the path of each request. The rules are in [`policy/agent.yaml`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/policy/agent.yaml):

- A host that is not on the list gets a `403`.
- A host with rules takes only the methods and the paths of its rules.
- A push and a write to issues and pull requests go to one GitHub repository only.
- A merge, a file removal, a gist, a fork and GraphQL get a `403`.
- If a rule matches, the proxy replaces the placeholder with the real token and sends the request.

The real tokens are files in a folder in RAM. Your user, root and the proxy can read them. A stop of the sandbox deletes them.

### Builds without a token

The agent runs `docker build` as on any host. The build goes to a second container, the builder, through a Unix socket. The builder runs BuildKit. It has no token.

The builder is on its own internal network. It reaches the Internet only through its own proxy. This proxy checks host names only ([`policy/builder.yaml`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/policy/builder.yaml)). It holds no token and no CA. The agent and the builder share no network. The build cache is in memory, and a new container starts empty.

### The hard edges

![The security controls of each container](diagrams/security-controls.png)

gVisor runs the agent and the builder. The two proxies run on runc as a user that is not root. The agent and the proxies have a read-only root file system, no capabilities and `no-new-privileges`.

The builder is the exception. BuildKit keeps three capabilities and runs with no seccomp filter. gVisor still handles each system call of a build.

Docker enforces the memory, CPU and process limits of each container. No container uses swap, so the real tokens stay off the disk. The proxies also turn off core dumps for the same reason.

### The limits

The sandbox limits the damage. It does not make the agent safe. These risks stay:

- gVisor is not a microVM. A bug in gVisor can give an attacker access to your host.
- The proxy reads every request. A bug in the proxy can expose the real tokens.
- A prompt injection can still change what the agent tries to do. The model and the client handle that.
- A write to `main` needs branch protection on GitHub. A rule in the proxy cannot see the branch.
- Malware can plant a hook in `.claude/settings.json` or `.vscode/tasks.json` in the clone. Read these files in each diff.
- Data can leave through a listed host. A host with no rules takes any method. Review the list often.
- The `docker` group is root on the host. Put only the user of the sandbox in it.
- The builder has no seccomp filter. A build step can make any system call, and gVisor is the wall.

### Further reading

- Anthropic: [Beyond permission prompts: making Claude Code more secure and autonomous](https://www.anthropic.com/engineering/claude-code-sandboxing)
- Claude Code docs: [Sandboxing](https://code.claude.com/docs/en/sandboxing) and [Security](https://code.claude.com/docs/en/security)
- Simon Willison: [The lethal trifecta for AI agents](https://simonwillison.net/2025/Jun/16/the-lethal-trifecta/)
- Simon Willison: [Agents Rule of Two and The Attacker Moves Second](https://simonwillison.net/2025/Nov/2/new-prompt-injection-papers/)
- OWASP: [Top 10 for Agentic Applications](https://genai.owasp.org/2025/12/09/owasp-top-10-for-agentic-applications-the-benchmark-for-agentic-security-in-the-age-of-autonomous-ai/)

### Try it

The code and the README are in my repo: [engineersdaybook/.devcontainer](https://github.com/raghav19/engineersdaybook/tree/main/.devcontainer). Start with these files:

- [`README.md`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/README.md): the setup, the run flow and the fixes for common errors.
- [`compose.yaml`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/compose.yaml): the four containers, the networks, the limits and the mounts.
- [`policy/agent.yaml`](https://github.com/raghav19/engineersdaybook/blob/acf6d66f4691b2a14f39630f963deb52a5342216/.devcontainer/policy/agent.yaml): the allowlist, the path rules and the token swap.

This is a personal setup. It assumes `ghcr.io` and Bitwarden Secrets Manager. The README lists what to change for another registry or secret manager.

What can your agent reach today?

## Images

Upload these files to Medium in this order:

1. `diagrams/concepts.png`: the picture under the opening paragraph. Use it as the cover image too.
2. `diagrams/architecture.png`: the picture in the section "How a request leaves".
3. `diagrams/security-controls.png`: the picture in the section "The hard edges".

Medium does not render Markdown tables. Make the table in the section "How the sandbox limits each case" an image, or paste it as a GitHub gist.

## Alt text

1. How to design an agent sandbox: the six foundations. A host computer holds the wall, the network gate and the key holder. The wall holds the agent, the software, the workspace and the saved state. The network gate and the key holder are outside the wall. You allow or deny the actions of the sandbox.
2. The agent sandbox and the builder. The agent sandbox and the agent proxy are on one internal network. The builder and the builder proxy are on another. Each proxy is the only way to the Internet for its container. Bitwarden gives the tokens to the agent proxy only. A Unix socket joins the agent to the builder.
3. The security controls of each container. The agent proxy, the builder proxy and the agent sandbox each have a list of controls. These include a read-only root file system, no capabilities, memory and process limits, and no swap. The agent proxy also has the allowlist, the path rules and the token swap.
