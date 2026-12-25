# Handoff: the agent behind the nono proxy only

Written 2026-12-25 09:40 UTC. Each claim was true at that time. Before you act, check the state again: the branch, the PR, the spike results.

## Update: the spike ran

The spike ran on the host on 2026-12-25 and passes, after one correction of its profile. The results are in sections 9 to 12 of the [research note](../research/nono-native-devcontainer.md). Next steps 1 and 2 are done. Three results change the planned change:

- Put the endpoint rules on the domain (`allow_domain` with `endpoints`), not only on the credential.
- Use `cmd://` for the GitHub token. A `file://` token goes stale.
- The owner confirmed the open trade below on 2026-12-25: only the agent uses the proxy, and all other tools get normal network access.
- Section 10 of the note has the full policy with methods, `git push`, Claude Code and the MCP servers. It has two traps: name the port of the k3s host (`kubernetes:6443`), and start nono with no AWS key in its environment.
- Put the profile in `/etc/nono`, not in `/run/sandbox/configs`. The agent can still see the policy in `NONO_CAP_FILE`, but it cannot change what nono enforces.
- Section 11 has command and call blocking. Put the real limits in the endpoint rules (`operations` for AWS). `command_policies` stops mistakes only, and it needs two corrections: Python with no group write, and the hooks folder in `executable_dirs`.
- Section 12 has the target profile, tested as a whole: [`agent-profile.json`](../research/nono-native-spike/agent-profile.json). The build starts from this file.
- The stored Qwen API key is not valid. The live iron-proxy gets the same `401`.

Decisions of the owner on 2026-12-25:

- Rootful Docker stays. PR #797 (rootless) waits.
- The credentials come from a service on the host, through a Unix socket. nono asks for each credential when it needs it. No token file stays in the sandbox. `init.sh` makes a new socket at each start.
- A mount mask hides the socket from the agent. The shell and VS Code use the same service, with no login. The agent has placeholders only.
- The agent can delete in the local k3s cluster. It cannot delete in an EKS cluster.
- Full `sandbox-admin` for the agent is the choice for k3s. Open: a pod that the agent starts does not use the nono proxy. Confirm this before the k3s PR.
- The ports get a separate discussion.

Next: the ADR that supersedes ADR 0004.

## Goal of the owner

Make the devcontainer simpler, faster and lower-latency, with no loss of security. Remove the iron-proxy container. The agent alone runs in nono. Its only network is the nono proxy: `--isolate net` (a network namespace with only loopback). The nono proxy injects the credentials. The profile is root-owned in the image, so the agent cannot change it. Keep rootful Docker with the default runtime (no rootless).

## State

- Branch `research/nono-native-devcontainer`. The PR on this branch holds the note, the spike and this handoff.
- Research note: [`docs/research/nono-native-devcontainer.md`](../research/nono-native-devcontainer.md). Section 8 has the nono setup for agents (nono on the host, or one container for each agent). It compares that setup with this devcontainer.
- Spike: [`docs/research/nono-native-spike/`](../research/nono-native-spike/README.md). **It did not run yet.** The sandbox has no Docker API, so the owner runs it on the host. The command and the pass values are in its README.
- The old verdict "keep the containers": [`docs/research/agent-sandbox-single-container.md`](../research/agent-sandbox-single-container.md) and ADR 0004. That verdict assumed that nono guards a container that the shell and VS Code share. The owner's model guards only the agent, so that verdict does not apply to it.

## Decisions and open points

- Owner decision: the agent must have no network except the nono proxy. `--isolate net` is required, not optional.
- The planned change, after a passed spike:
  1. Add a seccomp profile to `configs/`: the Docker default plus `unshare` and `setns`.
  2. Move the agent to a network that is not internal. Remove the `proxy` service, the CA mount and `HTTPS_PROXY`.
  3. Move the rules of `policy/agent.yaml` into `configs/nono-agent.json`: `linux.isolate.network`, the allowlist, the endpoint rules, and the credential routes. The routes are the GitHub token through `cmd://` with a 300 s cache, the Claude and Qwen tokens from files, one `aws_auth` route for each AWS service, and k3s with `tls_ca`.
  4. Write a new ADR that supersedes ADR 0004.
- The owner did not yet confirm this trade: the shell and VS Code run outside nono, with open egress, and they can read the token files (the supervisor has the same uid). Confirm it with the owner before the ADR.
- Not in the note yet: the nono 0.84 schema has `tls_client_cert` and `tls_client_key` on credential routes. So nono can send a client certificate from a file. This corrects part of the mTLS claim in section 5 of the note.
- The spike shows these unknowns: the `file://` path form, the phantom token in the `Authorization: Bearer` header, the RFC1918 result (test 7), and whether `unshare` and `setns` are sufficient for `--isolate net`.
- The nono docs do not agree about `--cap-add=SYS_PTRACE` for domain filtering in Docker (section 8 of the note).

## Next steps

1. Get the spike log from the owner (`/tmp/nono-native-spike.log` on the host). Compare each test with the pass value in the spike README.
2. Write the results in the note (a new section 9), and change the line "It did not run yet". Then update the PR.
3. If the spike passes, get approval of a plan or a tracking issue (`docs/agents/delivery-flow.md`) before you change `.devcontainer/`.

## Suggested skills

- `research`: for new facts about nono. Read `docs/agents/research-wiki.md` (Search and Ingest) first.
- `pr`: for the PR body.
- `asd-ste100`: on all the text you write.
- `writing-for-agents`: if you edit `AGENTS.md` or `.devcontainer/AGENTS.md`.
- `domain-modeling`: for the ADR that supersedes ADR 0004.
