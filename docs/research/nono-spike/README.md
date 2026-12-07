# nono spike

Evidence for [agent-sandbox-nono-for-claude](../agent-sandbox-nono-for-claude.md). The live sandbox does not use these files.

| File | What it tests |
|---|---|
| `run.sh`, `inside.sh`, `profile.json` | nono in a throwaway agent container, with no network. |
| `test.sh`, `live-test.sh`, `claude-profile.json`, `compose.*.yaml` | Each tool and MCP server through iron-proxy, without nono and in nono. |
| `up.sh` | The agent of the gVisor setup, started again on `runc`. |
| `e2e.sh` | The final setup: start times, the proxy path, the blocked paths, mise trust, git hooks and Claude. |

`run.sh` and `test.sh` need nono 0.83 in `PATH` on the host.
