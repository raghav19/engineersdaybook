---
status: accepted
---

# The agent runs on the host in nono, with no container

Claude runs on the host in nono, in its own clone. iron-proxy runs as a user service and is the only way out. This setup replaces the devcontainer.

## Decision

- **nono is the wall.** The agent can write only to `~/agents`. It has its own network, and only iron-proxy is in reach.
- **iron-proxy holds the tokens.** The agent sees placeholders. The proxy also runs in nono.
- **Root owns the running setup.** nono does not stop `chmod` on a file of the same user. So the copy in `/usr/local/lib/dev-agent` belongs to root. The policy of the proxy is in `~/.config/dev-agent`, so that a change needs no password. nono stops each write there.
- **mise installs everything.** `mise -C .dev bootstrap` applies the files in `.dev/`. Each project under `code/` has its tools in its own `mise.toml`.

## Why

The devcontainer had 83 files, three containers and its own image. The host setup gives the agent the same limits on files, network and tokens, with fewer parts.

## Consequences

- The agent shares the kernel with the host, with no container between them. The devcontainer shared it too.
- The agent has no cluster and no Qwen Code. It can only read AWS.
- The ADRs of the devcontainer are only in the Git history: [`.devcontainer/docs/adr`](https://github.com/raghav19/engineersdaybook/tree/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr).
