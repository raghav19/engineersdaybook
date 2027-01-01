# The guardrails against the OWASP lists

This page compares the [design](design.md) with two OWASP lists. It shows what the design solves, what it only reduces, and what stays open.

**The project is not built yet.** Each row says what the design does when its PR of [#878](https://github.com/raghav19/engineersdaybook/issues/878) is done. The tests of PR 9 must prove it.

- **Solved:** the guardrail stops the risk in this setup.
- **Reduced:** the guardrail limits the risk or the damage.
- **Open:** the design has no guardrail for it.

## OWASP MCP Top 10 (2025, beta)

Source: [OWASP/www-project-mcp-top-10](https://github.com/OWASP/www-project-mcp-top-10).

| Risk | Status | Guardrail | What is left |
|---|---|---|---|
| **MCP01** Token Mismanagement & Secret Exposure | Reduced | The real credentials are only in the cluster. Claude holds a placeholder. The gateway hides secrets in results. | The tokens live long. Short-lived tokens come later. |
| **MCP02** Privilege Escalation via Scope Creep | Solved | An allow list for each GitHub ID. Each change is a pull request. The GitHub token works for one repo only. | All sessions of a person have the same rights. |
| **MCP03** Tool Poisoning | Reduced | Only registered servers and listed tools. The gateway checks arguments and results. | A server can change a tool and keep its name. A hash of the description comes with the first small vendor. |
| **MCP04** Software Supply Chain Attacks & Dependency Tampering | Reduced | Pinned images and charts. A bad package on the laptop stays in nono. | The vendor can change the code of a hosted server. |
| **MCP05** Command Injection & Execution | Reduced | Each command of Claude runs in nono. The gateway checks the arguments of each tool call. | A command can still change each file in the folder of its session. |
| **MCP06** Intent Flow Subversion | Reduced | The damage has a limit: listed tools, one repo, and your review of each pull request. | No part detects the hidden instruction. |
| **MCP07** Insufficient Authentication & Authorization | Solved for people | A GitHub login and a signed token on each call. The GitHub ID decides. | The gateway does not know that the caller is Claude. Attestation comes later. |
| **MCP08** Lack of Audit and Telemetry | Reduced | The gateway logs the person, the tool, and allow or deny. Kubernetes logs who reads or changes a Secret. | The logs stay in the cluster. There is no alert and no protection against a change of the log. |
| **MCP09** Shadow MCP Servers | Solved | nono lets Claude reach only the gateway. The gateway has only registered servers. | A local server can run in the sandbox, but it gets no other network. |
| **MCP10** Context Injection & Over-Sharing | Reduced | Each session has its own folder. The gateway hides secrets in results. | Claude sees all other data that a listed tool returns. |

## OWASP Top 10 for Agentic Applications (2026)

Source: the titles in [GenAI-Security-Project/GenAI-LLM-Top10](https://github.com/GenAI-Security-Project/GenAI-LLM-Top10/blob/main/2026/final/Appendix_A_Related_Framework_Mappings.md). Read the [full list of OWASP](https://genai.owasp.org/2025-12-09/owasp-top-10-for-agentic-applications-the-benchmark-for-agentic-security-in-the-age-of-autonomous-ai/) for the definitions.

| Risk | Status | Guardrail | What is left |
|---|---|---|---|
| **ASI01** Agent Goal Hijack | Reduced | The same as MCP06. The rules are outside Claude, so a new goal gives no new tool. | No part detects the changed goal. |
| **ASI02** Tool Misuse & Exploitation | Reduced | No tool to merge, delete or create a repo. The gateway checks the repo in the arguments. | Claude can use a listed tool in a bad way. There is no rate limit yet. |
| **ASI03** Identity & Privilege Abuse | Reduced | Claude cannot read the login token or a real credential. It runs as its own Linux user. | All people share one GitHub token. Attestation comes later. |
| **ASI04** Agentic Supply Chain Vulnerabilities | Reduced | The same as MCP04. | The same as MCP04. |
| **ASI05** Unexpected Code Execution (RCE) | Reduced | nono limits the files and the network of each command. An escape lands in `claude-agent`, which cannot open your home folder. | The sandbox and the laptop share one kernel. |
| **ASI06** Memory & Context Poisoning | Open | Each session has its own folder. | No part checks the memory files that Claude keeps between sessions. |
| **ASI07** Insecure Inter-Agent Communication | Does not apply | One agent, and no agent calls another agent. | Agents in pods will need it: the gateway and mTLS between them. |
| **ASI08** Cascading Failures | Reduced | One agent, one repo, and no merge without you. | There is no limit on calls or cost yet. |
| **ASI09** Human-Agent Trust Exploitation | Reduced | You review each pull request, and CI checks it. The log shows what Claude did. | A person can approve a bad pull request. |
| **ASI10** Rogue Agents | Reduced | Delete the person in `access.yaml`, and the next call fails after Flux applies it. nono stops each other way out. | No part detects strange behavior. |

## What to do next about the gaps

These gaps have no PR in #878 yet:

1. **A rate limit for each person** at the gateway (ASI02, ASI08).
2. **Clean memory for each session**, so that one session cannot poison the next one (ASI06).
3. **A copy of the log outside the cluster, and an alert** for many refused calls (MCP08, ASI10).
