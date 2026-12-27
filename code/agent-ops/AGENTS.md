# agent-ops

Read `docs/design.md` for the design and `README.md` for the commands.

- Take each kind and field of a manifest from the schema: `mcp__flux-schema-catalog__grep_catalog`, then `grep_schema`. Never write fields from memory. If the server is off, tell the user.
- To test on a cluster, read the section "The test cluster" of `.devcontainer/docs/networking.md` (repo root).
- The recipes `up` and `down` run only on the host.
