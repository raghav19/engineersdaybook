---
status: accepted
---

> On 2026-12-25 we checked this decision again, with `nono proxy` and iron-proxy as services on the host. Both remove containers and add no protection. The decision stays. [ADR 0007](0007-nono-proxy-on-the-host.md) has the rejected option.

# Keep the proxy in its own container

The agent and iron-proxy stay in two containers. One container works as a firewall for the agent user, but it adds privileges and adds no security. We keep this decision for now.

## Considered options

- **nono's own network filter, with no iron-proxy.** The shell, VS Code, Herdr and the git hooks run outside nono, so no filter applies to them.
- **iron-proxy as a second user in one container.** Each process in the container then has a route to the Internet.
- **The same, with firewall rules by user.** Only the proxy user can connect. In a test, the rules stopped the agent user. But the container needs `NET_ADMIN` and a root step at start. A flush of the rules gave the agent user a direct route. The real tokens would be in the container of the agent.

Consider this again if the sandbox must run where only one container can run.

Tests: [agent-sandbox-single-container](../../../docs/research/agent-sandbox-single-container.md).
