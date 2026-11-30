# Sandbox network

The agent sandbox sits on an internal Docker network. Its only way out is the proxy, which allows only the hosts in `.devcontainer/policy/agent.yaml`. The builder has its own proxy and its own list in `.devcontainer/policy/builder.yaml`.

If a tool, download or API call gets a `403` inside the sandbox, the target host is likely missing from the list. Do not try to work around it. Name the host to the user. Tell the user to run the command for the call on the host:

| The call | The command |
|---|---|
| A `FROM` or `RUN` step of `docker build` | Add the host to `policy/builder.yaml`. Then run `docker compose -p sandbox down && devcontainer up --workspace-folder .` |
| Every other call, including the registry login of `docker build` | Add the host under `domains` in `policy/agent.yaml`. Then run the reload call in `.devcontainer/README.md#allow-a-host` |

The reload call applies the edit at once, so retry the call when the user confirms. The same two steps apply a wildcard (`*.example.com`) or a path rule.
