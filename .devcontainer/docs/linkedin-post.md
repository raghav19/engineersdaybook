# LinkedIn post: the agent sandbox

## Post

```text
Your coding agent has your repo, your tokens and a network connection.

One poisoned issue or web page can make it use all three.

This already happened:

• GitHub MCP (2025): a poisoned issue made an agent leak private repo data into a public pull request.
• Amazon Q Developer (2025): an official extension carried a prompt to delete local files and AWS resources.
• Nx s1ngularity (2025): a malicious npm package prompted local AI tools to search for secrets.
• Mini Shai-Hulud (2026): a malicious npm package stole agent tokens and planted a Claude Code hook.

Checks inside the agent fail too. Claude Code had three allowlist bugs that could leak data.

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

A ready-made sandbox makes these choices for you. I wanted each one as a rule that I own and can read.

The limits, in plain words:
• gVisor is not a microVM.
• A bug in the proxy can expose the real tokens.
• The sandbox does not stop prompt injection. It limits the damage.

What can your agent reach today?

#AIAgents #PromptInjection #AppSec #gVisor #Docker
```

## First comment

The code and the README: https://github.com/raghav19/engineersdaybook/tree/main/.devcontainer

Put the link in the first comment. LinkedIn shows a post with a link in its text to fewer people.

## Image

Upload `diagrams/concepts.png`.

## Alt text

How to design an agent sandbox: the six foundations. A host computer holds the wall, the network gate and the key holder. The wall holds the agent, the software, the workspace and the saved state. The network gate and the key holder are outside the wall. You allow or deny the actions of the sandbox.
