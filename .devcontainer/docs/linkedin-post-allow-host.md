# LinkedIn post: allow a host for research

## Post

```text
My coding agent cannot read the open web. That is on purpose.

In my agent sandbox, all traffic goes through one proxy. For a while, the proxy let the agent GET any public host, so research just worked. But a poisoned web page can make the agent put data in the URL of a GET. No proxy rule stops that.

So I closed it. The proxy now allows only the hosts on my list. Every other host gets a 403.

When the agent needs a new source, the loop is short:

1. The agent gets a 403.
2. The agent looks for the fact in my notes and on the hosts that are already open.
3. If it finds nothing, it lists the hosts that the research needs, with one reason for each. It marks each fact from those hosts as unverified.
4. I read the list and approve the hosts that I trust.
5. I run one command for each host: just allow-host docs.example.com. It adds the host to one file and reloads the proxy. No restart.
6. The agent retries.
7. The agent saves the facts as a note in my repo. I keep the host edit local and do not commit it.

Four things make this work:
• I decide. The reload endpoint listens on the loopback of the proxy container, and the policy file is read-only for the agent.
• The agent asks only when it has no other source, and it asks for a set of hosts, not one host for each 403. I make one decision, not ten.
• The agent says what it could not verify. It does not fill the gap from memory.
• The list in git stays short and reviewed. A research host is a local edit, and the note keeps the facts. The next run needs no host.

The cost: each new source needs me. A listed host can still carry data out, so I add a host only when the task needs it.

How does your agent get access to the web?

#AIAgents #PromptInjection #AppSec #DevContainers #Docker
```

## First comment

The two steps and the reload command: https://github.com/raghav19/engineersdaybook/blob/main/.devcontainer/README.md#allow-a-host

The flow as a diagram: https://github.com/raghav19/engineersdaybook/blob/main/.devcontainer/docs/flows.md#allow-a-host-flow

The rule that the agent follows: https://github.com/raghav19/engineersdaybook/blob/main/docs/agents/sandbox-network.md

Put the links in the first comment. LinkedIn shows a post with a link in its text to fewer people.
