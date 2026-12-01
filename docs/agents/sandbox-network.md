# Sandbox network

The agent sandbox sits on an internal Docker network. Its only way out is the proxy, which allows only the hosts in `.devcontainer/policy/agent.yaml`. The builder has its own proxy and its own list in `.devcontainer/policy/builder.yaml`.

If a tool, download or API call gets a `403` inside the sandbox, the target host is likely missing from the list. Do not try to work around it. In research, first look for the fact in `docs/research/` and on the hosts of `agent.yaml`. When a source there gives the fact, use it and go on. Otherwise ask the user to approve the hosts:

1. Name every host that the task needs, with one reason for each. The reason is the source that you will cite. The user approves the whole set, so you do not ask again for each host.
2. Mark each fact from a blocked host as unverified. Name the host that would confirm it.

After the user approves, tell the user to run the command for the call on the host:

| The call | The command |
|---|---|
| A `FROM` or `RUN` step of `docker build` | Add the host to `policy/builder.yaml`. Then run `docker compose -p sandbox down && devcontainer up --workspace-folder .` |
| Every other call, including the registry login of `docker build` | Add the host under `domains` in `policy/agent.yaml`. Then run `just proxy-reload` |

The reload applies the edit at once, so retry the call when the user confirms. The same two steps apply a wildcard (`*.example.com`) or a path rule.

A host for research stays a local edit of the user. Do not put it in a commit or a pull request. Save the facts in a note in `docs/research/`. The next run finds them there and needs no host. A host that a build or a tool needs goes into the file by a pull request.
