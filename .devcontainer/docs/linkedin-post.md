# LinkedIn post: the agent sandbox

## Post

```text
Your coding agent has your repo, your tokens and a network connection.

One poisoned issue or web page can make it use all three.

This already happened. In each case, nothing sandboxed the agent or the tool:

• GitHub MCP (2025): a poisoned issue made an agent read private repos and put the data in a public pull request. The token reached more than the task needed.
• Amazon Q Developer (2025): an official extension carried a prompt to delete local files and AWS resources. The agent had the files and the AWS rights of the user. Only a syntax error stopped it.
• Nx s1ngularity (2025): a malicious npm package prompted the AI tools on the machine to search for secrets. It ran where tokens and a network route were in reach.
• Mini Shai-Hulud (2026): a malicious npm package stole agent tokens and ~/.claude.json. It planted a Claude Code hook that runs again when someone opens the repo.

Checks inside the agent fail too. Claude Code had three allowlist bugs that could leak data. So the gate must sit outside the agent.

The cause is three things together:
1. The agent reads text that you did not write.
2. It reaches private data.
3. It can send data out.

The agent has to read, so you cannot remove the first one. A filter is not enough, because one missed attack is enough.

So I built my own agent sandbox on one idea: assume that the agent is fooled. Then limit what it can do.

Six foundations do this:
1. The wall: gVisor, a user-space kernel, not the host kernel.
2. The workspace: a private clone. Your checkout is read-only.
3. The network gate: no route out. One proxy allows listed hosts, methods and paths.
4. The key holder: the agent holds placeholders. The proxy holds the real tokens.
5. The saved state: you decide what stays after a restart.
6. You: you approve actions, read the log and can stop it.

I use it as a normal dev container. I run two commands:

devcontainer up --workspace-folder .
devcontainer exec --workspace-folder . herdr

One devcontainer.json starts four containers: the agent, the builder and one proxy for each. Its hooks make a new CA, fetch the tokens into RAM and clone the repo. The wall, the gate and the key holder are in the config. They are not in my habits.

The agent runs docker build as on any host. The builder, which has no token, does the build.

The limits, in plain words:
• gVisor is not a microVM.
• A bug in the proxy can expose the real tokens.
• The sandbox does not stop prompt injection. It limits the damage.

What can your agent reach today?

#AIAgents #PromptInjection #AppSec #DevContainers #Docker
```

## First comment

The code and the README: https://github.com/raghav19/engineersdaybook/tree/main/.devcontainer

The entry file: https://github.com/raghav19/engineersdaybook/blob/efadb18ea236caf8bfd585e4b71c6cdc13788b0b/.devcontainer/devcontainer.json

Put the link in the first comment. LinkedIn shows a post with a link in its text to fewer people.

## Image

Upload `diagrams/agent-sandbox.png`. It holds three diagrams, one below the other: the six foundations, the architecture and the security controls.

## Alt text

Three diagrams of the agent sandbox. First, the six foundations. A host computer holds the wall, the network gate and the key holder. The wall holds the agent, the software, the workspace and the saved state. The network gate and the key holder are outside the wall. You allow or deny the actions of the sandbox. Second, the architecture. The agent sandbox and the agent proxy are on one internal network. The builder and the builder proxy are on another. Each proxy is the only way to the Internet for its container. Bitwarden gives the tokens to the agent proxy only. A Unix socket joins the agent to the builder. Third, the security controls. The agent proxy, the builder proxy and the agent sandbox each have a list of controls. These include a read-only root file system, no capabilities, memory and process limits, and no swap. The agent proxy also has the allowlist, the path rules and the token swap.
