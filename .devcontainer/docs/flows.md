# Flows of the agent sandbox

## The idea

- You build the agent image once for each change of `agent/`.
- Each session starts with `devcontainer up`. `init.sh` runs first, on the host.
- Each request of a tool goes through the proxy. Only the proxy holds tokens.
- A new host needs one edit of `policy/agent.yaml` and one reload call. No container restarts.
- Each AI agent starts in nono, from a shell alias.

## The picture

[![The agent sandbox and its proxy](diagrams/architecture.png)](diagrams/architecture.svg)

## Once: build the agent image

### Agent image flow

The host builds the agent image and pushes it. The commands are in [Update the agent image](../README.md#update-the-agent-image).

```mermaid
sequenceDiagram
    participant You
    participant CLI as devcontainer CLI
    participant Docker as Docker on the host
    participant GHCR as ghcr.io
    You->>CLI: docker buildx build --output push, tag = git tree sha of agent/
    CLI->>Docker: build agent/Dockerfile
    Docker->>GHCR: read the layer cache (tag cache)
    Docker->>GHCR: push the image and the layer cache
    You->>GHCR: docker buildx imagetools inspect
    GHCR-->>You: the digest
    You->>You: pin tag and digest in compose.yaml, then commit
```

## Each start

### Start flow

`devcontainer up` runs `init.sh` on the host, then starts the containers. For a new proxy, `init.sh` asks for your password.

```mermaid
sequenceDiagram
    participant You
    participant CLI as devcontainer CLI
    participant Init as init.sh
    participant BW as Bitwarden
    participant Compose as Docker Compose
    participant Agent as agent sandbox
    You->>CLI: devcontainer up
    CLI->>Init: initializeCommand, on the host
    alt the agent proxy runs
        Init-->>CLI: exit, the proxy has its CA, tokens and key
    else no agent proxy runs
        Init->>You: ask for the password of the access token
        You-->>Init: the password
        Init->>Init: make the secrets folder and a new CA
        Init->>BW: bws secret list, with the decrypted access token
        BW-->>Init: the API tokens
        Init->>Init: write one file for each token, then a key for the reload API
    end
    CLI->>Compose: up
    Compose->>Compose: start the proxy, wait until healthy
    Compose->>Agent: start
    opt a new container
        CLI->>Agent: lifecycle/on-create.sh: home files, clone,<br/>config links
    end
    CLI->>Agent: lifecycle/post-start.sh: shell cache with the aliases,<br/>/tmp/agent/cc-socks, then /tmp/sandbox-ready
    You->>CLI: devcontainer exec herdr
```

The agent starts only after the proxy is healthy. The agent is healthy after `lifecycle/post-start.sh` writes `/tmp/sandbox-ready`. A running proxy keeps the CA, the tokens and the key that it read at its start.

### Agent start flow

You type `claude` in a shell or a Herdr pane. The mise alias starts it in nono.

```mermaid
sequenceDiagram
    participant You
    participant Shell as your shell
    participant Nono as nono
    participant Agent as claude
    You->>Shell: claude
    Shell->>Nono: alias: nono run --profile configs/nono-agent.json -- claude
    Nono->>Nono: apply Landlock and seccomp from the profile
    Nono->>Agent: start, with TMPDIR and the mise folders of the agent
    Agent->>Agent: tools, hooks and MCP servers inherit the limits
```

nono stays as the parent of the agent. A path, socket or signal outside the profile gets `Permission denied`.

## Each request

### Egress request flow

Your shell and each agent follow this path. The proxy swaps a placeholder for a token.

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
        alt the address of the host is private
            Proxy-->>Tool: an error, and no connection to the host
        else the address is public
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

- **CA and tokens:** `init.sh` writes them for each new agent proxy. A running proxy keeps what it read at its start. A stop of the sandbox deletes the files, through the service `secrets-cleanup`.
- **Volume `sandbox-home`:** the clone, the logins and the histories. `docker compose -p sandbox down` keeps it.
- **Volume `sandbox-cache`:** the tool caches. `docker compose -p sandbox down` keeps it.
- **`/tmp/agent`:** the temp files and mise state of the agents. A restart of the container wipes it.

## Where each part is in the repo

- `../init.sh`: the CA and the tokens.
- `../compose.yaml`: the containers, the networks and the mounts.
- `../lifecycle/`: `on-create.sh` and `post-start.sh`.
- `../policy/agent.yaml`: the rules of the proxy.
- `../agent/Dockerfile`: the agent image.
- `../agent/tools/agents.toml` and `../configs/nono-agent.json`: the aliases and the nono profile.

## What comes next

- [Networking](networking.md)
- [Security controls](security-controls.md)
