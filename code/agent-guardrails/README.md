# agent-guardrails

The guardrails around an AI agent: the sandbox, the identity, the access to tools, the credentials and the log.

They target the lethal trifecta: private data, untrusted content and a way out, all in one agent.

Claude Code reaches each MCP server and the Claude API only through one gateway. The gateway checks the person and the program on each call, allows only the tools of that person, and adds the real credentials.

**Status: in progress.** Only the design exists. Nothing ran on a cluster yet.

- [Design](docs/design.md): the flows, the decisions and what comes later
- [ADRs](docs/adr/): why the design has its main parts
- [The guardrails against the OWASP lists](docs/owasp.md): which risks the design solves, which it mitigates and which stay open
- [Diagrams](docs/diagrams/README.md)
- Plan and state of the work: [#878](https://github.com/raghav19/engineersdaybook/issues/878)
