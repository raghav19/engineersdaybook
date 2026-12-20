# Handoff: k3s with crun, and a group for the admin kubeconfig (deferred)

Written on 2026-12-20 21:19 UTC. Each statement was true at that time. The state can be different now. Before you do a step, check the branches, PRs and issues.

The index of all handoff documents is `docs/handoff.md`. Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, `docs/agents/host-handoff.md` and `code/agent-ops/README.md#get-started`.

## Goal of the next session

Do item 8 of the tracking issue [#774](https://github.com/raghav19/engineersdaybook/issues/774) again, when the owner asks for it. Item 8 changes the k3s on the host in two ways:

1. `crun` becomes the default runtime of k3s, not `runc`.
2. k3s writes the admin kubeconfig `/etc/rancher/k3s/k3s.yaml` with mode `0640` and the group `k3s-admin`, not mode `644`.

## State of the work

- The owner closed PR [#783](https://github.com/raghav19/engineersdaybook/pull/783) on 2026-12-20, with no merge. The owner wants to do it later. The full change is commit `40e9ab0a` on the branch `feat/k3s-crun-dropin`.
- The research note [`docs/research/k3s-crun-and-kubeconfig-group.md`](../../../../docs/research/k3s-crun-and-kubeconfig-group.md) comes to `main` with this handoff. It has the k3s and containerd sources.
- `code/agent-ops/README.md` on `main` still installs k3s with `K3S_KUBECONFIG_MODE="644"`. Thus each local user, and each subuid, can read the admin key. After a container escape on rootless Docker, the agent process runs as a subuid of the owner (`100999`). With mode 644, it can read the key and get root on the host. Item 8 closes this gap. Until it merges, the gap stays open.
- #782, #779 and #780 of #774 are merged. Item 8 needs no other item, and no other item needs item 8.

## Decisions of the owner

Do not offer the other options again without a new reason.

| Topic | Choice |
|---|---|
| k3s mode | Standard rootful k3s. The owner said no to rootless k3s. |
| Runtime | `crun` as the default runtime of k3s. |
| Token | The proxy always replaces the placeholder token with the real token on the way out. The sandbox never holds the real token. |
| Admin kubeconfig | Mode `0640` and the group `k3s-admin`. |
| Timing | Deferred on 2026-12-20. Keep the research. Close #783. |

## The k3s drop-in of #783

The file was `code/agent-ops/clusters/k3s/config.yaml.d/agent-ops.yaml`. The host path is `/etc/rancher/k3s/config.yaml.d/agent-ops.yaml`.

```yaml
default-runtime: crun
write-kubeconfig-mode: "0640"
write-kubeconfig-group: k3s-admin
```

For the README steps (install `crun`, the group, the drop-in, the restart and the checks), see the diff of `code/agent-ops/README.md` in #783.

## Next steps

1. Create a branch from `origin/main`. Take the drop-in, the README diff and the justfile diff from `40e9ab0a`. Do not take the research files, because they are already on `main`. → verify: `git diff origin/main --stat` shows only these three files.
2. Ask the owner about the four open choices of #783: the file name `agent-ops.yaml`, the justfile change, the removed README line about a shared host, and the image `busybox:1.37` of the test pod.
3. Run `just check` in `code/agent-ops`. → verify: each summary line says `Invalid: 0`.
4. Open the PR. Write `Part of #774` at the top of the body.
5. The owner runs the README steps on the host. → verify: `stat -c '%a %G' /etc/rancher/k3s/k3s.yaml` prints `640 k3s-admin`, and the test pod shows `binary_name` `/usr/bin/crun`.

## Not verified

The sandbox has no k3s, so no step ran on a live k3s.

- The exact output of `crictl inspect` on a k3s node with `crun`.
- That k3s makes the RuntimeClass `crun` before you install `crun`.

## Traps

- Write the mode with quotes. The k3s parser uses YAML 1.1, and it reads a bare `0640` as the number 416. k3s then sets mode `0416`.
- `just check` runs `flux-schema` on all of `clusters/k3s`. It fails on the drop-in, because the drop-in is not a Kubernetes manifest. #783 added `--skip-file config.yaml.d`.
- k3s reads the drop-in and finds `crun` only when it starts. After you install the drop-in, restart k3s. Pods that ran before the restart keep `runc` until they restart.
- A new group applies only after a new login.

## Suggested skills

- `writing-for-agents`, then `asd-ste100`: for the README change.
- `pr`: for the PR body.
- `research`: only if the k3s facts can have changed since 2026-12-20. Read the research note first.
