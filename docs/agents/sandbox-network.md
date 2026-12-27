# Sandbox network

The only way out is the proxy. It allows the hosts in `.devcontainer/policy/agent.yaml`. A `403` usually means that the host is not in the list. Do not work around it.

1. In research, look for the fact in `docs/research/` and on the allowed hosts first.
2. If it is not there, stop. Name every host that the task needs, with one reason for each, and ask the user to approve the set.
3. After the approval, ask the user to add the hosts under `domains` in `policy/agent.yaml` on the host, and to run `just proxy-reload`. Then retry.

- Mark a fact from a blocked host as unverified, and name the host.
- A host for research stays a local edit of the user. A host that a build or a tool needs goes in a PR.
