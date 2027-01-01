# The guardrails against the OWASP lists

This page compares the [design](design.md) with two OWASP lists. It shows which risks the design solves, which it mitigates, and which stay open.

The design starts from the [lethal trifecta](design.md#the-idea). In the two lists, it is the attack behind MCP06, MCP10, ASI01 and ASI02.

**The project is not built yet.** Each row says what the design does when its PR of [#878](https://github.com/raghav19/engineersdaybook/issues/878) is done. The tests of PR 10 must prove it.

- **Solved:** the guardrail stops the risk in this setup.
- **Mitigated:** the guardrail makes the risk or its damage smaller, but a part stays. The last column names that part.
- **Open:** the design has no guardrail for it.

Most rows are **mitigated**. No product or design stops prompt injection fully today, so the page says what stays.

## OWASP MCP Top 10 (2025, beta)

Source: [OWASP/www-project-mcp-top-10](https://github.com/OWASP/www-project-mcp-top-10).

| Risk | Status | Guardrail | Residual risk |
|---|---|---|---|
| **MCP01** Token Mismanagement & Secret Exposure | Mitigated | Claude holds no credential of a service. The app key stays in OpenBao, outside the cluster. The GitHub token lives 1 hour. The gateway hides secrets in results. | The app key lives long. Claude can read its own Claude login. |
| **MCP02** Privilege Escalation via Scope Creep | Solved | An allow list for each GitHub ID. Each change is a pull request. The GitHub token works for one repo only, and has only the rights that the tools of the person need. | All sessions of a person have the same rights. |
| **MCP03** Tool Poisoning | Mitigated | Only registered servers and listed tools. The gateway checks arguments and results. | A server can change a tool and keep its name. A hash of the description comes with the first small vendor. |
| **MCP04** Software Supply Chain Attacks & Dependency Tampering | Mitigated | Pinned images and charts. A bad package on the laptop stays in nono. | The vendor can change the code of a hosted server. |
| **MCP05** Command Injection & Execution | Mitigated | Each command of Claude runs in nono. The gateway checks the arguments of each tool call. | A command can still change each file in the folder of its session. |
| **MCP06** Intent Flow Subversion | Mitigated | Lockdown mode hides the public content of strangers. The damage has a limit: listed tools, one repo, and your review of each pull request. | Lockdown mode is a filter and not a boundary. No part detects a hidden instruction. |
| **MCP07** Insufficient Authentication & Authorization | Solved | Two signed tokens on each call: the GitHub login of the person, and the SVID of nono. The GitHub ID must be the same in both. | A person with root on the laptop can change the parts there. |
| **MCP08** Lack of Audit and Telemetry | Mitigated | The gateway logs the person, the tool, and allow or deny. Kubernetes logs who reads or changes a Secret. The [audit trail](design.md#logs) is an immutable store for 90 days, and Claude cannot reach it. A rule in the gateway keeps tokens out of it. | Root on the laptop can stop the upload, or change a log before it. There is no alert yet. |
| **MCP09** Shadow MCP Servers | Solved | nono lets Claude reach only the gateway. The gateway has only registered servers. | A local server can run in the sandbox, but it gets no other network. |
| **MCP10** Context Injection & Over-Sharing | Mitigated | Each session has its own folder. The gateway hides secrets in results. | Claude sees all other data that a listed tool returns. |

## OWASP Top 10 for Agentic Applications (2026)

Source: the titles in [GenAI-Security-Project/GenAI-LLM-Top10](https://github.com/GenAI-Security-Project/GenAI-LLM-Top10/blob/main/2026/final/Appendix_A_Related_Framework_Mappings.md). Read the [full list of OWASP](https://genai.owasp.org/2025-12-09/owasp-top-10-for-agentic-applications-the-benchmark-for-agentic-security-in-the-age-of-autonomous-ai/) for the definitions.

| Risk | Status | Guardrail | Residual risk |
|---|---|---|---|
| **ASI01** Agent Goal Hijack | Mitigated | The same as MCP06. The rules are outside Claude, so a new goal gives no new tool. | No part detects the changed goal. |
| **ASI02** Tool Misuse & Exploitation | Mitigated | No tool to merge, delete or create a repo. The gateway checks the repo in the arguments, and limits the calls of each person. | Claude can use a listed tool in a bad way, below the limit. |
| **ASI03** Identity & Privilege Abuse | Mitigated | Claude cannot read the SVID or the credential of a service. Its login token does not open the gateway without the SVID. | Your other programs can start Claude and give it work. GitHub shows the same bot for each person. |
| **ASI04** Agentic Supply Chain Vulnerabilities | Mitigated | The same as MCP04. | The same as MCP04. |
| **ASI05** Unexpected Code Execution (RCE) | Mitigated | nono limits the files and the network of each command. | An escape from nono lands in the agent user, which can get an SVID. The sandbox and the laptop share one kernel. |
| **ASI06** Memory & Context Poisoning | Mitigated | Each session has its own folder. At each start, you [approve what changed](design.md#you-approve-what-claude-remembers) in the memory of Claude. | A person can approve a wrong memory. A session can also change the memory that it reads itself. |
| **ASI07** Insecure Inter-Agent Communication | Does not apply | One agent, and no agent calls another agent. | Agents in pods will need it: the gateway and mTLS between them. |
| **ASI08** Cascading Failures | Mitigated | One agent, one repo, a limit of calls for each person, and no merge without you. | The limit counts calls. A few bad calls are still possible. |
| **ASI09** Human-Agent Trust Exploitation | Mitigated | You review each pull request, and CI checks it. The log shows what Claude did. | A person can approve a bad pull request. |
| **ASI10** Rogue Agents | Mitigated | Delete the file of the person in `users/`, and the next call fails after Flux applies it. nono stops each other way out. | No part detects strange behavior. |

## What to do next about the gaps

No row is open. The next step is an alert for many refused calls (MCP08, ASI10).
