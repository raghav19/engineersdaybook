# Handoff: SPIRE node attestation on the host, built and ready to install

Written on 2026-12-13 at about 20:40 UTC. The index of all handoff documents is `docs/handoff.md` at the root of the repo.

Each claim in this document was true when I wrote it. Check branches, PRs and the host before you act on a claim.

## Goal

Step 1 of the sandbox identity is the node attestation: a SPIRE server and a SPIRE agent on the host, with `x509pop`. The agent built it and tested it in the sandbox with the real binaries. Next, the owner installs it on the host. After that come the prek hook for the mock and then step 2, the workload attestation.

This handoff continues [`spire-host-node-attestation-2026-12-13.md`](spire-host-node-attestation-2026-12-13.md). Its traps are still valid.

The owner made the scope smaller in this session. The work stops when SPIRE issues an SVID to the workload. The `mtls` helper and the gateway (agentgateway or Istio) check that SVID. They are a later flow.

## State of the work

| Item | State |
|---|---|
| #690: `lib/hooks/check-spec/spiffe.py`, its test, its prek hook | Merged |
| #692: `host/spec.yaml`, ADR 0003, the SPIFFE section of `docs/agents/specs.md` | Merged |
| #696: `host/` (CA script, configs, units, `mock.sh`, `tests/mock-test.sh`, README) | Merged |
| #693: the research note `spire-x509pop-attestation-messages.md` | Open. It left #690 because of the CI rule of #689. |
| #695 (another session): `check-spec.py` became `check-spec/terraform.py` | Merged |
| The install on the host | Not started. The owner runs it. |
| The prek hook for `tests/mock-test.sh` | Not started |

Read these. Do not copy them here:

- The decisions: [ADR 0003](../adr/0003-the-host-runs-its-own-spire-server.md). It has the six choices of the owner and the checks of the owner.
- The end state: [`host/spec.yaml`](../../host/spec.yaml).
- The install steps: [`host/README.md`](../../host/README.md).
- The evidence of the mock: the body of PR #696.

## Decisions of the owner in this session

- The owner approved the recommended option of each of the six open choices. ADR 0003 records them.
- The gateway is a later flow. See "Goal".
- ADR 0003 is the host server. The ADR of the workload attestation gets the number 0004. It replaces ADR 0001 (the delegate of the microVM).
- The owner wrote "new TCSPI or Node CA" about the node CA key. The agent did not understand it. The agent kept the key on disk, root only, and kept TPM out of scope. Ask the owner if it matters.

## Next steps

| # | Who | Work | Check |
|---|---|---|---|
| 1 | Owner | On the host: steps 1 to 7 of `host/README.md`, then the checks of the owner in ADR 0003. The host needs `uv`, `openssl` and `curl`. | Step 7 prints nothing and exits 0. Each check of the owner passes. |
| 2 | Agent | A PR that adds the prek hook for `tests/mock-test.sh` to `prek.toml`, and nothing else | The hook passes in the sandbox and in CI |
| 3 | Owner | Merge or close #693 | Closed or merged |
| 4 | Agent | Fix the section "Draft a Terraform spec" of `docs/agents/specs.md`. It still names `lib/hooks/check-spec.py` and `adapter: terraform`, which #695 removed. | Each path in the section exists |
| 5 | Agent and owner | Design step 2 (see below) | The owner answers each open question |
| 6 | Agent | Close the stale PRs #279, #280, #241 and #171, if they are still open | No open PR changes `.msb/` |
| 7 | Owner | Remove the old worktrees: `spire-host-agent`, `check-spec-spiffe`, `awi-host-node-spec`, `awi-host-node-impl`, `research-spire-x509pop` | `herdr worktree list` does not show them |

### Step 2: the workload attestation

Start with these questions, one at a time:

1. What calls the Workload API? If the agent container calls it, the key enters that container. The design of 2026-12-12 keeps the key in the `mtls` helper. The owner moved the helper to a later flow, so this question is open again.
2. Which selectors does the entry use? The design of 2026-12-12 recommends the Compose labels and `image_config_digest`. See [`agent-sandbox-container-workload-identity.md`](../../../../docs/research/agent-sandbox-container-workload-identity.md).
3. How does the spec show an entry? `check-spec/spiffe.py` accepts only the block `node-attestation` today. A block `workload-attestation` needs the output of `spire-server entry show -output json`.

Also in step 2:

- The `spire-agent` user needs the Docker socket for the `docker` attestor. ADR 0003 already gives this as the reason for two users.
- `CONTEXT.md` and `docs/workload-attestation.md` still describe the msb microVM design. Update them with ADR 0004.

## Not verified

- The units and the install steps on a real systemd. The sandbox has no `systemd-analyze`.
- That the host has `uv`.
- An SVID renewal of the agent. The default `default_x509_svid_ttl` is 1 hour. The mock stops after a few seconds.
- `tests/mock-test.sh` in CI. No hook runs it yet. A GitHub runner must download SPIRE (about 60 MB) and listen on `127.0.0.1:8081`.

## Traps

- nono allows a Unix socket only directly in `/tmp/agent/cc-socks`, and not in a subfolder. `mock.sh` puts its sockets in `$PLUGIN_UNIX_SOCKET_DIR` when nono sets it. In other places, a connect gives `Permission denied`.
- A Unix socket path has at most 108 bytes. A path in a worktree is longer, and the error is `connect: invalid argument`.
- `/tmp` is a tmpfs of 512 MB. Other processes use it too, and it can be full for a short time. The SPIRE binaries (257 MB) stay in `host/.cache/`, which git ignores. Under nono, you cannot make a new folder in `~/.cache`.
- After an error, `spire-server` does not exit on SIGTERM. A server that is still running holds port 8081, and the next run fails with errors that do not name the cause. Look for a `spire-server run` process before you run the mock again. Kill it by pid.
- `pgrep -f <text>` also finds your own shell, because the text is in its command line. `kill $(pgrep -f ...)` kills that shell.
- The SPIRE agent does not start without at least one workload attestor. `agent.conf` has `unix` for this reason.
- The proxy blocks `curl` to `api.github.com` (403), so you cannot read a CI log. Run the CI step by hand on the branch.
- The CI rule of #689: a PR that changes an existing check file (`prek.toml`, `lib/hooks/*`, a `spec.yaml`, a test) can change only check files. A code PR can add a new test file. Plan the PRs before you write them.

## Research

- [`spire-x509pop-attestation-messages.md`](../../../../docs/research/spire-x509pop-attestation-messages.md) (in #693, not on `main` yet).
- [`agent-sandbox-container-workload-identity.md`](../../../../docs/research/agent-sandbox-container-workload-identity.md): the plan for step 2.

## Suggested skills

- `grilling`: for the open questions of step 2.
- `domain-modeling`: for ADR 0004 and `CONTEXT.md`.
- `tdd`: for the mock cases of step 2, for example a wrong label or a wrong image.
- `writing-for-agents`: for the fix of `docs/agents/specs.md`.
- `asd-ste100` and `pr`: for each text and each PR body.
