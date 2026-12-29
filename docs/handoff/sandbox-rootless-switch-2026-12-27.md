# Handoff: the sandbox runs on rootless Docker, with a test cluster

Written on 2026-12-27 at 13:17 UTC. Each claim was true at that time. Before you act, check the branches, the PRs, the issue and the host again.

Tracking issue: #826. The decisions are in ADR 0009 (rootless Docker), ADR 0010 (the `secrets` sidecar) and ADR 0011 (the test cluster), in [`.devcontainer/docs/adr/`](https://github.com/raghav19/engineersdaybook/tree/111fc5d418b7447fbc0c496288166848600ede79/.devcontainer/docs/adr).

## State of the host

- The Docker context is `rootless`. Rootful Docker is stopped and disabled.
- The sandbox runs on rootless Docker with the real tokens. A request to the GitHub API through the proxy returns `200`.
- The test cluster of #835 runs. `kubectl get nodes` in the sandbox shows `k3s-server` and `k3s-worker` as `Ready`.
- The volume `sandbox-home` moved to rootless Docker. A comparison of the file lists found no lost work.
- The two old links are gone: `~/.config/docker/daemon.json` and the drop-in `rootless.conf`. A test container on the default network cannot reach the localhost of the host.
- The host clone has no worktrees. All branches are still there.

## Backups: ask the owner before you delete one

| What | Where |
|---|---|
| The original home volume, and the k3d cluster `slo-lab` (stopped) | `/var/lib/docker` |
| Unsaved files of 10 old worktrees, for example the Go course and old handoffs | `~/Projects/engineersdaybook-unsaved-2026-12-27` on the host. Its `README.txt` names the branch and commit of each one |
| The Tycho colors for Herdr | `git stash` in the host clone, with the name `herdr Tycho colors` |

## Decisions of the owner

These decisions are not in an ADR:

- `node.sh` of the cluster stays very small. Do not add firewall rules, a memory limit for the kubelet, or an image cleanup to it.
- The owner accepts that pods can reach the home network.
- The owner cleans the image cache by hand with `just cluster-clean-images`.
- Rootful Docker goes away later, not now.

## Next steps

1. Correct the setup docs. → done: no text tells the reader to wait for #797, and step 5 works on a host that has only an old agent image.
   - `.devcontainer/README.md` and `.devcontainer/docs/host-setup.md` say to wait for #797. It is closed with no merge, and `main` works without it.
   - Step 5 of `host-setup.md` reads the old volume with the new image. Rootful Docker may not have that image. Use the image of the old container there, and pull the new image into rootless Docker.
   - Step 5 must also say: do not stop rootful Docker, and do not start the sandbox, before the copy ends.
2. Clean the worktrees in the sandbox clone. It has more than 70. The owner did not answer this question yet, so ask first. Two Claude sessions worked there on 2026-12-27. → done: only worktrees with open or unsaved work stay.
3. Do items 8 and 9 of #826: the diagrams, then the docs without rootful Docker. → done: both PRs merge.
4. Remove rootful Docker after some days, with step 8 of `host-setup.md`. Ask the owner first. → done: the owner says that no backup in `/var/lib/docker` is necessary.

## Small open items

- `KUBE_TOKEN` in Bitwarden has no use now. The owner can delete it.
- The host guard in 4 justfiles under `code/` reads `SANDBOX_NAME`. Nothing in `.devcontainer/` sets this variable, so the guard never stops a run in the sandbox.

## Not tested

- A full Flux install of `agent-ops` on the final `node.sh`. The addons ran with `kubectl apply -k`.
- VS Code and Zed on rootless Docker.
- A restart of the host.
- Access to the cluster ports from a second device.

## Traps

- On a slow connection, Flux does not clone the repo in its 60 s limit. A Helm release can also reach its 5 min limit when the image cache is empty.
- `docker compose down -v` on the sandbox deletes the home volume.
- `find -xdev` does not stop at a Docker volume, because the volumes are on the same filesystem. A cleanup with it deleted the image cache one time.
- The user unit `mcp-egress-proxy` needs rootless Docker. After a restart of the daemon, check that it runs.

## Suggested skills

- `writing-for-agents` and `asd-ste100` for the docs in steps 1 and 3.
- `pr` for each PR body.
- `gitops-cluster-debug` for a problem with Flux on the test cluster.
