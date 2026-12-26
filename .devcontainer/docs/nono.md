# nono, the process sandbox of the agents

## The idea

- An AI agent runs commands that it did not plan: a prompt injection can tell it what to do. So the agent must not reach your keys, your sockets or your processes, even inside the sandbox.
- [nono](https://nono.sh) starts the agent with a list of what it can use: the profile. The kernel denies everything else with `Permission denied`.
- nono applies the limits once, at start. Each child of the agent (Bash, git, hooks, MCP servers) gets the same limits. No process can remove them.
- nono needs no root, no capability and no user namespace. So the container keeps the default Docker seccomp and AppArmor profiles.
- Only the agents run in nono. Your shell, VS Code and Herdr run outside it, in the same container.

## The picture

### How nono works

![How nono works](diagrams/nono-how.svg)

1. nono reads the profile and the groups of nono that the profile includes.
2. nono applies the profile to the agent process before the agent starts: Landlock rules and a seccomp filter. The children of the agent inherit both.
3. nono starts the agent and stays as its parent, the supervisor.
4. The agent makes system calls. Landlock checks each file path and each signal in the kernel.
5. For a connect to a Unix socket, seccomp stops the call and asks the supervisor. The supervisor checks the path and answers: allow, or `Permission denied`.

### What the profile allows

![How nono limits each agent](diagrams/nono.svg)

## The cast

In the agent container:

- **The alias:** `claude` and `qwen` are shell aliases. Each one runs `nono run --profile ... -- claude`.
- **nono:** the supervisor. It reads the profile, applies the limits and starts the agent. It stays as the parent of the agent.
- **The profile:** `configs/nono-agent.json`. It lists the paths, the sockets and the signals of the agent.
- **The agent:** Claude Code or Qwen Code, with all the processes that it starts.

In the host kernel:

- **Landlock:** denies a file path or a signal that the profile does not list.
- **seccomp:** sends each `connect` to a Unix socket to the nono supervisor. The supervisor checks the path against the profile.

## The flow

```mermaid
sequenceDiagram
    participant You as Your shell
    participant Nono as nono
    participant Kernel as Host kernel
    participant Agent as Claude Code
    You->>Nono: claude (alias of nono run --profile)
    Nono->>Kernel: apply Landlock and seccomp from the profile
    Nono->>Agent: start
    Agent->>Kernel: write a file in the clone
    Kernel-->>Agent: OK
    Agent->>Kernel: read ~/.ssh
    Kernel-->>Agent: Permission denied
    Agent->>Kernel: connect to the SSH agent socket
    Kernel->>Nono: seccomp: check the socket path
    Nono-->>Agent: Permission denied
```

Landlock checks a file or a signal in the kernel, with no help from nono. For a Unix socket, the kernel asks the nono supervisor. The start of the session is in [Flows](flows.md).

## Lifetimes

- **The limits:** live as long as the agent process. A new `claude` reads the profile again.
- **The profile:** a read-only mount. After you edit it, start the agent again. You do not restart the container.

## Why the design looks like this

- **nono, not gVisor:** each process start on gVisor took about 10 times longer. See [ADR 0003](adr/0003-nono-on-runc.md).
- **nono, not `bubblewrap`:** `bubblewrap` needs user namespaces, so the container would need weaker Docker profiles.
- **No network rule in nono:** the internal Docker network already sends all traffic to the agent proxy. Landlock filters TCP by port, not by address, and does not filter UDP. So the profile leaves the network to Docker, and local tests can use `localhost`. See [Networking](networking.md).
- **Your tools outside nono:** VS Code and Herdr need the sockets that the agent must not reach.
- **Tokens outside this container:** only the proxy and the service `secrets` mount the volume `tokens`, with the tokens and `AWS_CREDENTIALS`. The agent container holds placeholders. So no process in the agent container can read a token, in nono or outside it. nono limits the paths inside the agent container only.

## What nono does not stop

- **Local TCP.** The agent can listen on a port and connect to each port in the container, for example the VS Code Server. The internal network limits the addresses outside the container.
- **A kernel bug.** The container and nono share the host kernel. nono calls itself "a capability model, not a VM model".
- **A file that you run later.** The agent can edit the prek config and `.git/config` of the clone. Read them in each diff.
- **A race on the Unix socket check.** The seccomp check is not a Landlock wall. A deliberate program can reach a denied socket. The test is in [ADR 0005](adr/0005-host-buildkit-for-your-shell.md).
- **A plain `/opt/mise/shims/claude`.** It runs outside nono. Start the agents with `claude` and `qwen`.
- **A view of the file tree.** `stat` and `access` are not checked, so the agent can see the names of files that it cannot read.

nono is before version 1.0 and has no outside audit.

## The names

- **Profile:** the JSON file that lists what the agent can use.
- **Group:** a named set of rules in nono, for example `claude_code_linux`. The profile includes groups by name.
- **Supervisor:** the `nono run` process. It stays as the parent and checks each Unix socket connect.
- **`af_unix_mediation`:** the profile setting that turns on the Unix socket check.

## Where each part is in the repo

- `../agent/tools/agents.toml`: the nono version and the `claude` and `qwen` aliases.
- `../configs/nono-agent.json`: the profile.
- `../compose.yaml`: the read-only mount of the profile and the git hooks.
- `../README.md#the-agent-in-nono`: what each setting of the profile does, and how to grant a path.

## What comes next

- [The agent in nono](../README.md#the-agent-in-nono): grant a path when the agent gets `Permission denied`.
- [Security controls](security-controls.md): all the controls of the sandbox.
- Research: [nono-enforcement-and-network](../../docs/research/nono-enforcement-and-network.md), [agent-sandbox-nono-for-claude](../../docs/research/agent-sandbox-nono-for-claude.md).
