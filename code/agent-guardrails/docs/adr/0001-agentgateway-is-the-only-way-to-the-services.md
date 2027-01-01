---
status: accepted
---

# agentgateway is the only way from Claude to the services

Claude reaches each hosted MCP server and the Claude API only through agentgateway, in the cluster of this project. On each call to an MCP server, the gateway checks the person and the program, allows only the tools of that person, and adds the credential of the service. On a call to the Claude API it checks only the program, because the login of MCP does not apply there.

## Why

Claude can obey a hidden instruction. So the rules must be in a place that Claude cannot change. One gateway gives one list of tools, one place for the credentials and one log. A merge changes the rules at once, and no token on the laptop has to expire first.

## Rejected

- **Claude connects directly to each MCP server.** Claude then holds a real token for each service, and there is no common log.
- **Envoy AI Gateway (Agent Router).** It was the earlier plan for the gateway lab. This project has one central gateway, and agentgateway has the tool rules, the check of two tokens and the limit for each person.
- **The rights in the login token.** A signed token stays valid until it expires, also after a person loses a right.

## Consequences

- When the cluster does not run, Claude does not work.
- Each new service needs a route in the gateway first.
- nono also permits Dex and the login hosts of Claude. These are the only exceptions.
- The gateway is a valuable target. It gets the GitHub tokens, but not the key that makes them ([ADR 0002](0002-the-credentials-stay-in-openbao-outside-the-cluster.md)).
