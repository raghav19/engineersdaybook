# nono-native spike

Evidence for [nono-native-devcontainer](../nono-native-devcontainer.md), sections 9 to 12. The live sandbox does not use these files.

The question: can the agent alone go through the nono proxy, on rootful Docker with no iron-proxy container? The container has the default bridge network, not the `internal: true` network.

| File | What it does |
|---|---|
| `run.sh` | Runs `inside.sh` two times in a throwaway container from the agent image. Run 1 uses the Docker default seccomp profile. Run 2 adds `unshare` and `setns` without `CAP_SYS_ADMIN`, for `nono run --isolate net`. |
| `inside.sh` | The tests 0 to 10. Each test prints the pass value in its title. |
| `profile.json` | The nono profile: the GitHub App token from `file:///run/secrets/GH_TOKEN`, two endpoint rules on the credential and on the domain, and `registry.npmjs.org` as the only extra domain. |
| `agent-profile.json` | The target profile of the agent, with all rules. Section 12 of the note has its tests and traps. `run.sh` does not use it. |

## Run

On the host, with the sandbox up (`run.sh` reads the image of `sandbox-agent-1`), or with `IMAGE=<agent image>`:

```sh
docs/research/nono-native-spike/run.sh 2>&1 | tee /tmp/nono-native-spike.log
```

Run it from the repo root. It needs `docker`, `curl` and `jq` on the host. It mounts only `GH_TOKEN` of `$XDG_RUNTIME_DIR/sandbox-secrets`. The uid of `agent` in the image must be able to read that file.

## Tests

| Test | Proves | Pass |
|---|---|---|
| 1 | `--isolate net` starts with the one seccomp change | `ISOLATE-FAILED` in run 1, `ISOLATE-OK` in run 2 |
| 2 | The agent gets a phantom token | `PHANTOM` |
| 3 | Credential injection from a file | `200` |
| 4 | Endpoint rules | `403` |
| 5 | Domain allowlist | `200`, then not `200` two times |
| 6 | No direct egress past the proxy | `000` two times |
| 7 | A private address (RFC1918) through the proxy | record it |
| 8 | The agent cannot read the token file | `SECRET-BLOCKED` |
| 9 | Landlock blocks a write to a file that the agent uid owns | `CONFIG-BLOCKED` |
| 10 | The agent cannot read the memory map or environment of the supervisor | `ENVIRON-BLOCKED`, `MAPS-BLOCKED` |

Run 1 runs tests 2 to 10 without `--isolate`. Compare test 6 in both runs: run 1 shows the seccomp path of nono, run 2 shows the network namespace.

## Result

2026-12-25, kernel 7.3.10, Docker 29.10.1, nono 0.84.0: all tests pass with this `profile.json`. In the first run, test 5 failed: `api.github.com` gave `200`. The cause was the profile, which had endpoint rules on the credential only. Section 9 of the note has the results, the controls and the extra tests.

## Not covered

- The seccomp profile is `seccomp/v0.3.0` of `moby/profiles`. The engine on the host can embed a different version.
- A host with AppArmor can also block `unshare`. Arch Linux does not turn on AppArmor by default.
- The full policy, `git push`, the agents and the MCP servers. Sections 10 to 12 of the note have these tests.
