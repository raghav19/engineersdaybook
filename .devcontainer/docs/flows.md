# Flows of the agent sandbox

## The idea

- A workflow builds the agent image after each change of `agent/` and each Monday.
- Each session starts with `devcontainer up`. `initializeCommand` runs first, on the host.
- Each request of a tool goes through the proxy. Only the proxy holds tokens.
- A new host needs one edit of `policy/agent.yaml` and one reload call. No container restarts.
- Each AI agent starts in nono, from a shell alias.

## The picture

[![The agent sandbox and its proxy](diagrams/architecture.png)](diagrams/architecture.svg)

## Each change of the image: build the agent image

### Agent image flow

The workflow `publish-sandbox-image` builds the agent image and pushes it. A merge that changes `agent/` or `devcontainer.json` starts it, and so does the schedule each Monday. The commands by hand are in [Update the agent image](../README.md#update-the-agent-image).

```mermaid
sequenceDiagram
    participant You
    participant GH as GitHub
    participant CI as publish-sandbox-image
    participant GHCR as ghcr.io
    You->>GH: merge a change of agent/ or devcontainer.json
    Note over CI: The schedule also starts it, each Monday 05:00 UTC.
    GH->>CI: start the workflow
    CI->>CI: tag = sha1 of the tree of agent/ and the blob of devcontainer.json
    CI->>GHCR: read the layer cache (tag cache)
    CI->>CI: docker buildx build, TOOLS_WEEK = the ISO week
    CI->>GHCR: push the image and the layer cache
    CI->>GH: open or update the pin PR on the branch pin-sandbox-image
    You->>GH: merge the pin PR
    You->>You: restart the sandbox
```

A new `TOOLS_WEEK` runs `mise install` again, so a fuzzy version such as `claude = "2.1"` gets the newest release.

## Each start

### Start flow

`devcontainer up` runs `initializeCommand` on the host, then starts the containers in order.

```mermaid
sequenceDiagram
    participant You
    participant CLI as devcontainer CLI
    participant Compose as Docker Compose
    participant Secrets as secrets
    participant BW as Bitwarden
    participant GH as GitHub
    participant Agent as agent sandbox
    You->>CLI: devcontainer up
    CLI->>CLI: initializeCommand on the host: decrypt the access token, copy the cluster CAs, check BuildKit
    CLI->>Compose: up
    Compose->>Secrets: start
    Secrets->>Secrets: make a CA and a key for the reload API
    Secrets->>BW: bws secret list, with the access token
    BW-->>Secrets: the API tokens
    Secrets->>GH: ask for a token of the GitHub App
    GH-->>Secrets: a token that lives 1 hour
    Secrets-->>Compose: healthy, all files are in the volume tokens
    Compose->>Compose: start the proxy, wait until it is healthy
    Compose->>Agent: start
    opt a new container
        CLI->>Agent: lifecycle/on-create.sh: home files, clone
    end
    CLI->>Agent: postStartCommand: the folders that nono grants
    You->>CLI: devcontainer exec herdr
```

The agent starts only after the proxy is healthy. A running proxy keeps the CA, the tokens and the key that it read at its start.

### Agent start flow

You type `claude` in a shell or a Herdr pane. The mise alias starts it in nono.

```mermaid
sequenceDiagram
    participant You
    participant Shell as your shell
    participant Nono as nono
    participant Agent as claude
    You->>Shell: claude
    Shell->>Nono: alias: nono run --profile configs/nono-agent.json --allow-cwd -- claude
    Nono->>Nono: apply Landlock and seccomp from the profile, plus the current folder
    Nono->>Agent: start, with TMPDIR and the mise folders of the agent
    Agent->>Agent: tools, hooks and MCP servers inherit the limits
```

nono stays as the parent of the agent. A path, socket or signal outside the profile gets `Permission denied`.

## Each request

### Egress request flow

Your shell and each agent follow this path. The proxy swaps a placeholder for a token. A `docker build` from your shell does not use this path: the host `buildkitd` runs the build, and the proxy does not see it ([ADR 0005](adr/0005-host-buildkit-for-your-shell.md)).

```mermaid
sequenceDiagram
    participant Tool
    participant Proxy as iron-proxy
    participant Host as Listed host
    Note over Tool: A tool that ignores HTTPS_PROXY<br/>gets network unreachable.
    Tool->>Proxy: CONNECT through HTTPS_PROXY<br/>10.200.0.2:18080
    alt a rule matches the host, the method and the path
        Proxy->>Host: send the request on the network default
        Host-->>Proxy: the response
        Proxy-->>Tool: the response
    else no rule matches
        Proxy-->>Tool: 403
    end
```

### Request decision flow

The agent proxy judges each request in this order:

```mermaid
sequenceDiagram
    participant Tool
    participant Proxy as agent proxy
    participant Host as The host
    Tool->>Proxy: CONNECT host:443
    Proxy-->>Tool: the tunnel is open
    Tool->>Proxy: TLS with the proxy CA, then the request
    alt the method and the path match no rule
        Proxy-->>Tool: 403
    else a rule matches
        opt a placeholder is in a header and the host is in its rule
            Proxy->>Proxy: replace the placeholder with the real token
        end
        alt the address is private, outside the Docker networks
            Proxy-->>Tool: an error, and no connection to the host
        else the address is public, or in the Docker networks
            Proxy->>Host: send the request over a new TLS connection
            Host-->>Proxy: the response
            Proxy-->>Tool: the response
        end
    end
```

The proxy reads the method and the path after it ends TLS with its CA. A host in `domains` takes every method and every path. A host in `rules` takes only the methods and the paths of its rules, so a write goes to one GitHub repository only. The proxy refuses to connect to a private address (`upstream_deny_cidrs`), also for a listed host. The Docker networks (`172.16.0.0/12`) are the one exception: [Read the cluster](../README.md#read-the-cluster).

## Each new host

### Allow a host flow

A call to an unlisted host gets `403`. You edit the policy and call the reload API. The commands are in [Allow a host](../README.md#allow-a-host).

```mermaid
---
title: Allow a host flow
---
sequenceDiagram
    participant Tool
    participant Proxy as agent proxy
    participant You
    Tool->>Proxy: a request to a new host
    Proxy-->>Tool: 403
    Tool->>You: name the host
    You->>You: add the host under domains in policy/agent.yaml
    You->>Proxy: POST /v1/reload, through docker compose exec
    alt the policy is valid
        Proxy->>Proxy: swap in the new policy
    else the policy is broken
        Proxy-->>You: 422, the old policy stays
    end
    Tool->>Proxy: retry
    Proxy-->>Tool: the response
```

## Lifetimes

- **CA and tokens:** the service `secrets` writes them into a tmpfs volume at each start. The files are gone when no container uses the volume: after a stop, and after a hard kill.
- **GitHub token:** it lives 1 hour. The service `secrets` makes a new one each 30 minutes, and the proxy reads it within 5 minutes.
- **Volume `sandbox-home`:** the clone, the logins and the histories. `docker compose -p sandbox down` keeps it.
- **Volume `sandbox-cache`:** the tool caches. `docker compose -p sandbox down` keeps it.
- **`/tmp/agent`:** the temp files and mise state of the agents. A restart of the container wipes it.

## Where each part is in the repo

- `../devcontainer.json`: `initializeCommand`, the commands on the host.
- `../secrets.sh`: the CA and the tokens.
- `../compose.yaml`: the containers, the networks and the mounts.
- `../lifecycle/`: `on-create.sh`.
- `../policy/agent.yaml`: the rules of the proxy.
- `../agent/Dockerfile`: the agent image.
- `../agent/tools/agents.toml` and `../configs/nono-agent.json`: the aliases and the nono profile.

## What comes next

- [Networking](networking.md)
- [Security controls](security-controls.md)
