# Handoff: the agent sandbox on `runc` with nono (2026-12-07)

Written on 2026-12-07 at 17:45 CET. Each statement was true at that time. It can be out of date now. Check the state of each branch, PR and container before you act on it.

For the sandbox as it runs, read [`.devcontainer/README.md`](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/README.md) first.

## Goal of the owner

The owner runs most agent sessions in the sandbox. The owner wants a sandbox that is fast, and that keeps real tokens away from the agent. gVisor was too slow, so nono now sandboxes only the agents, on `runc`.

## Where the work stands

| Work | PRs | State |
|---|---|---|
| nono on `runc`, no gVisor, no builder. [ADR 0003](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr/0003-nono-on-runc.md) | #549 to #557 | Merged |
| The token files go when the sandbox stops. A close of VS Code stops the sandbox. | #558, #560 | Merged |
| Keep the proxy in its own container. [ADR 0004](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr/0004-keep-two-containers.md) | #561 | Merged |
| A password opens the Bitwarden token. `bws` saves no login state. | #562, #563 | Merged |
| VS Code extensions and settings | #564, #565 | Merged. The extensions work. The settings do not. |
| Update of the vendored agent skills | #567 | Open |

## Checked on 2026-12-07, after a restart of the VM

| Item | Result |
|---|---|
| Agent image | `f5257cc657db`. The containers `agent`, `proxy` and `secrets-cleanup` run. |
| VS Code extensions | All 7 are installed. The proxy refused hosts under `gallerycdn.vsassets.io`, and the installs still passed. The allowlist needs no change. |
| VS Code settings | Not applied. None of the settings of `devcontainer.json` is in the machine settings file of the container. |
| VS Code sockets from nono | `connect()` gives `PermissionError` for all 6 socket paths. The helper script of Dev Containers is not readable. No VS Code variable is set. The test sent no data. |

## Next steps

1. Apply the VS Code settings.
   - The file `~/.vscode-server/data/Machine/settings.json` is in the `sandbox-home` volume. It dates from 2026-12-05.
   - On 2026-12-07, VS Code wrote its settings marker again and did not change the file.
   - Inference: VS Code writes no settings when the file exists.
   - Test: delete the file with the markers in [`lifecycle/on-create.sh`](https://github.com/raghav19/engineersdaybook/blob/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/lifecycle/on-create.sh).
   - Check: after a new container and a VS Code attach, `grep -c gitAuthentication` on the file prints 1.
   - Then correct the Extensions part of the README. It says that the script applies the settings, and that is not true.
2. Run the checks of the VS Code section of the README, also the ones marked "Not checked yet". Check each fact that the section states about the VM. The owner runs the commands, in the VS Code window.
3. Ask the owner if a fresh "Reopen in Container" shows the password prompt. Only the `devcontainer` CLI was tested.

## VS Code terminal speed (still slow)

- A shell with the arguments of a VS Code terminal ran a command in about 150 ms.
- The network round trip time of the owner was some hundreds of milliseconds. The delay began outside the sandbox and outside the VM.
- Inference: the network is the main cause of the slow start of a VS Code terminal.
- The owner can use `devcontainer exec --workspace-folder . herdr` from an SSH terminal. It took about 1.1 s to start.

## Decisions of the owner

Do not open these again unless the owner asks.

- Two containers, not one (ADR 0004).
- A close of VS Code stops the sandbox. This is the default of `shutdownAction`.
- The owner sets the password with the `age` command. There is no script for it.
- The start time of `claude` stays. nono reads the full binary at each start. See [`agent-sandbox-startup-time.md`](../research/agent-sandbox-startup-time.md).

## Local branches, not pushed

The owner decides if they go to this public repo.

| Branch | Content |
|---|---|
| `research-vscode-sandbox` | A note on VS Code speed. Its part on the settings is older than the checks above. |
| `research-systemd-creds` | A note on `systemd-creds`. |

## Traps

- Never run `docker compose -p sandbox down` with `-v`. It deletes the `sandbox-home` volume.
- Never read a token file, and never decrypt the real credential.
- A `docker run` of the agent image needs `--user agent`.
- A script that waits for terminal output can stay alive in the sandbox. Check with `pgrep -x python3`.
- [`docs/agents/skills.md`](../agents/skills.md) says not to run the scripts of a skill update before you read them.

## Research

- [`agent-sandbox-nono-for-claude.md`](../research/agent-sandbox-nono-for-claude.md)
- [`agent-sandbox-single-container.md`](../research/agent-sandbox-single-container.md)
- [`nono-enforcement-and-network.md`](../research/nono-enforcement-and-network.md)
- [`herdr-with-nono.md`](../research/herdr-with-nono.md)

## Suggested skills

Call these with the Skill tool.

| Skill | When |
|---|---|
| `diagnosing-bugs` | Next step 1 |
| `writing-for-agents` | You edit the README |
| `asd-ste100` | Before you finish |
| `pr` | You write a PR body |
