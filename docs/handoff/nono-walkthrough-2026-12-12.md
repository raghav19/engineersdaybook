# Handoff: the nono walkthrough of the agent sandbox, with the findings and the open fixes

Written on 2026-12-12 at 22:09 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branches, the PRs, `configs/nono-agent.json` and the running sandbox.
Read first: `AGENTS.md`, `.devcontainer/docs/nono.md`, `.devcontainer/README.md` (section "The agent in nono") and `docs/agents/pull-requests.md`.

## Goal

The owner wanted to understand how nono limits the agents in the devcontainer, and why the design looks like this. No code changed in this session. The session found some gaps in the docs, the diagrams and the profile. The next session fixes them, one concern for each PR.

## What the session explained

The owner now understands this model. Use it as the level of detail for the owner: the parts of the repo and the mechanism names, not the kernel internals.

- The layers: Docker on `runc` protects the host. nono protects the owner's shell, VS Code and Herdr from the agent, in the same container. The internal network and iron-proxy are the only way out. The real tokens stay in the proxy container.
- nono has 4 controls in this sandbox: files (Landlock `allow`, `read`, `deny` and the required groups), signals (Landlock scoping), Unix sockets (seccomp and the supervisor) and environment (`set_vars`).
- Landlock and the signal scoping are kernel walls. The Unix socket check is not: a program can race it.
- Each child of the agent gets the same limits. Claude Code permission rules check only the command text, so they are not a wall.
- `--isolate` and bubblewrap need user namespaces. The default Docker seccomp profile blocks them, and rootless Docker does not change that. A user namespace does not protect against a kernel bug. Only gVisor or a microVM does that.

The facts are in these documents. Do not copy them:

- `.devcontainer/docs/nono.md`, `.devcontainer/docs/security-controls.md`, ADR 0003 and ADR 0005 in `.devcontainer/docs/adr/`.
- Research: [`nono-enforcement-and-network.md`](../research/nono-enforcement-and-network.md), [`agent-sandbox-nono-for-claude.md`](../research/agent-sandbox-nono-for-claude.md), [`nono-docker-socket-block.md`](../research/nono-docker-socket-block.md), [`podman-sandbox-runtimes.md`](../research/podman-sandbox-runtimes.md), [`microvm-vs-gvisor-agent-sandbox.md`](../research/microvm-vs-gvisor-agent-sandbox.md).

## Findings of this session

Each finding is [measured] in the running agent container on 2026-12-12, with nono 0.83.0 on kernel 7.3.6, unless it says otherwise.

1. **5 profile paths get no grant.** `nono run --dry-run -v` lists no rule for them, because the folders do not exist when nono starts:
   - `$HOME/.local/state/claude`
   - `$HOME/.local/share/claude`
   - `$HOME/.cache/uv`
   - `$HOME/.plannotator`
   - `$HOME/.agents`

   The agent cannot make them later, because their parent folders are not writable.
2. **`nono.png` overstates the mise deny.** The red box "Files your shell runs" says that the agent cannot reach "your mise state". `nono why` says that `~/.local/state/mise` is readable through the group `mise_manager`. nono denies only a write.
3. **The diagrams do not show 2 facts.** `nono.png` and `security-controls.png` have no row for `environment.set_vars`. They do not show that the Unix socket check is weaker than the file and signal rules.
4. **A writable folder in the `PATH` of the agent.** The dry run warns: "PATH entries the sandbox can write to: `/tmp/nono-browser-<random>`". Not investigated. It is possibly the URL opener of the outer nono session.
5. **Stale `Related:` lines.** `agent-sandbox-nono-for-claude.md` and `nono-enforcement-and-network.md` say that the profile limits TCP to the proxy port. PR #617 removed that rule, and the profile has no `network` key. [repo]
6. **The host kernel changed.** The notes of 2026-12-07 have kernel 6.12. This session has `7.3.6-17-omarchy`. So the fact "no `/dev/kvm`" in `microvm-vs-gvisor-agent-sandbox.md` can be stale. [inference]
7. **No user namespace in the agent.** `unshare -U true` gives `Operation not permitted`. The test ran inside nono, so the nono filter can also be a cause.
8. **The contents of `cc-socks`.** `/tmp/agent/cc-socks` holds one `<pid>.sock` for each running Claude session. The README says that `PLUGIN_UNIX_SOCKET_DIR` is for the plugin sockets of Terraform and tflint. Both uses share the folder.
9. **The required deny paths are not listed in the repo.** The README names them in one sentence. `nono profile groups <name>` prints each list, for example `deny_credentials`.

## Next steps

Each step is one PR. Ask the owner which steps to do. The owner did not choose yet.

1. **The 5 missing folders.** For each path, decide if the agent needs it. Make the needed folders in `lifecycle/on-create.sh`, as #646 did for `$HOME/.sigstore`. Remove the other paths from the profile. Check: after a sandbox restart, `nono run --dry-run -v --profile /run/sandbox/configs/nono-agent.json --allow-cwd -- true` lists each remaining path.
2. **The nono diagram.** Edit `.devcontainer/docs/diagrams/nono.drawio`: add an "Environment" row, mark the socket row as "checked by the supervisor, not a kernel wall", and change the mise text to "write". Make the SVG and the PNG again, and update the row of `diagrams/README.md`. Read `docs/agents/diagrams.md` first. Check: the PNG shows the 3 changes.
3. **The stale research lines.** Add a `Related:` line for PR #617 under the `Source:` line of the 2 notes of finding 5. Do the Ingest section of `docs/agents/research-wiki.md`. Do not change the old findings.
4. **The `PATH` warning.** Find the source of `/tmp/nono-browser-*`. Find out if a process outside nono runs a program from it. Check the nono docs or source before you change the profile.
5. **Optional: one README line.** Name the command `nono profile groups` in the `filesystem` row of "The agent in nono". Ask the owner first: the owner prefers short READMEs.

## Discussed, no change

- `nono --isolate`, bubblewrap and user namespaces: rejected for the same reasons as in ADR 0003.
- Podman: plain `crun` has the same limits as Docker on `runc`. Only `krun` or `runsc` adds a separate kernel. The `krun` spike results are in `podman-sandbox-runtimes.md`.
- To get back protection against a kernel bug, a microVM for the agent only is the path. That is a design change, with its own ADR. First, the owner checks on the host: `ls -l /dev/kvm`.

## Open items

- Not checked: what Claude Code uses its `<pid>.sock` for. The use for local sessions and plugins is an inference.
- Not checked: if nono rollback records files now, and what the nono trust feature checks by default. The session read only `--help`.
- Not checked: the RBAC role of the kubeconfig of the agent.

## Traps

- **The classifier blocks live probes.** The Claude Code auto mode classifier refused a read of `~/.ssh`, a signal to an outer process and a connect to the outer sockets. Use `nono why --profile <file> --path <path> --op read` and `nono run --dry-run -v` instead. Both work inside a nono session.
- **nono grants only folders that exist at start.** A grant for a missing folder does nothing, and nono gives no error.
- **A profile change needs a new agent.** The running agent keeps its old rules. Start `claude` again. A restart of the container is not necessary.
- **The level of detail for the owner.** The owner asked for less kernel depth twice. Explain with the parts of the repo and the mechanism names. Go deeper only when the owner asks.

## Suggested skills

- `asd-ste100`: for all text, before each commit.
- `pr`: for the PR body.
- `writing-for-agents`, then `asd-ste100`: for a README change (step 5).
- `research`: for step 4, if the nono docs do not answer it.
