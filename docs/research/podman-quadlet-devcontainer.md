# Rootless Podman, a Quadlet proxy and the devcontainer

Question: Can the agent sandbox in `.devcontainer/` move from rootful Docker and Compose to rootless Podman, with iron-proxy as a Quadlet unit? Can the devcontainer CLI, VS Code and Zed still create and own the agent container, with nono in it?
Source: read on 2026-12-25. devcontainers/cli tag `v0.92.0` (`38106be`), and the changelog of `v0.93.0`. Podman tag `v6.2.1` (`3471162`): `docs/source/markdown/`, `pkg/systemd/quadlet/quadlet.go`, `cmd/podman/`, the vendored `go.podman.io/storage` and `go.podman.io/common`. Netavark `v2.1.0` (`8e91ad1`). aardvark-dns `v2.1.0` (`cd74176`). crun `1.31` (`a84965e`) and the release notes of `1.32`. microsoft/vscode-docs `main` at `98fd20e`. The installed Dev Containers extension `0.486.0`, which bundles CLI `0.91.0`. devcontainers/spec `main` at `c95ffee`. Zed tag `v1.33.0`: `docs/src/dev-containers.md` and `crates/dev_container/src/`. moby/profiles `seccomp/v0.3.0`, which `docker-v29.10.1` uses in `go.mod`. nono `main` at `d51bd46`: `docs/cli/usage/troubleshooting.mdx`. The man pages of systemd 262. The GitHub issues in the text. This repo at `956b115c`.
Related: [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): compares the rootless runtimes and recommends rootless Docker. This note adds the Podman detail that it did not check, and shows that `keep-id` is avoidable.
Related: [podman-sandbox-runtimes](podman-sandbox-runtimes.md): the Podman spikes with `krun` and gVisor. This note is about `crun` without gVisor.
Related: [k3d-rootless-engines](k3d-rootless-engines.md): k3d stays on rootful Docker, and the sandbox on Podman reaches its API.

Evidence tags: [doc] upstream docs, [src] upstream source, [issue] a GitHub issue or pull request. [advisory] a security advisory, [measured] a read-only command on the host, [repo] this repo, [inference] our conclusion. The container tests are in "Local tests".

## Answer

**Yes. Design A works in local tests with the devcontainer CLI. VS Code and Zed are not tested, and one open bug needs a workaround.** In design A, only iron-proxy is a Quadlet unit. The devcontainer CLI or the editor creates the agent container.

1. **The link between the two parts is `initializeCommand`.** It runs `systemctl --user start` for the proxy unit. The command waits until the proxy is healthy. The CLI then creates the agent on the Quadlet network. [src] [doc] [inference]
2. **The largest problem is an open bug.** `devcontainer up` and VS Code can hang after "Container started" when they create a container with Podman. A second try finds the running container and continues. The fix, PR #1363, is not merged. [issue]
3. **Use `--userns=host` in `runArgs`, not `--uidmap`.** Both stop `keep-id` in the CLI, and both give the agent host uid 100999. But `--uidmap` breaks Zed and makes a mapped copy of the image. [src]
4. **VS Code works with Podman, but Microsoft does not officially support it.** The setting applies to the whole VS Code, not to one project. [doc] [src]
5. **Zed also works by source, with three limits.** It has no Rebuild. It needs a valid `workspaceMount`. It does not pass `containerUser` to `podman run`. [src]
6. **The proxy lifetime is then independent.** The real tokens stay in RAM after you close the editor, until you stop the unit. [inference]
7. **The installed crun 1.31 has CVE-2026-133553.** Version 1.32 has the fix, but Arch does not ship it yet. `notmpcopyup` on each tmpfs should avoid the affected code until then. [advisory] [measured] [inference]

**Recommendation:** choose A if the owner wants Podman and Quadlet. The owner chose A on 2026-12-25. Move only after a trial in VS Code passes, with the list in "Conditions for design A". A simpler way exists. "D, proxy only" also gives a systemd-managed proxy and a native devcontainer. It keeps Docker, Compose and the stricter seccomp profile of Docker. If the hang of #1236 occurs often, stay on Docker until the fix ships. [inference]

## The designs

| Design | Agent container | Proxy | Verdict |
|---|---|---|---|
| **A** (target) | The CLI, VS Code or Zed creates it with `podman run` from `image`, `runArgs` and `mounts`. | A Quadlet `.container` and `.network`. | Works by source. Native Rebuild and Reopen stay. Risks: the hang of #1236, no official VS Code support for Podman, a weaker default seccomp profile, long `runArgs`. |
| **B** | A Quadlet unit with the devcontainer labels. | The same as A. | Rejected by the owner (2026-12-25): the devcontainer must create and own the agent container. |
| **C** | Docker Compose on the Podman API socket. | A Compose service. | Not recommended. The CLI applies no Podman handling on the Compose path (#1300, #863, both open). The proxy gets no systemd unit. |
| **D, whole stack** | Compose on Docker, as today. | A Compose service. One user unit starts the stack. | Works, and changes little. systemd supervises only the start command, not the proxy. |
| **D, proxy only** | Compose on Docker with only the service `agent`, on an external network. | A user unit that runs the proxy container with `docker run` in the foreground. | The simplest way to the goal. systemd gives order, credentials, restart and the journal. The container stays in the cgroup of the Docker daemon, so the systemd limits do not apply to it. Set the limits with Docker flags. Not tested. |

The two rows for D are [inference]. D keeps rootful Docker, until the change of ADR 0006 is done.

## User namespace of the agent

### What the CLI adds

- For Podman on Linux, `getPodmanArgs` adds `--security-opt label=disable`. It also adds `--userns=keep-id` when the remote user is not `root` or `0`. It skips `keep-id` only when a `runArgs` item matches `/--[ug]idmap(=|$)/`. [src] `src/spec-node/singleContainer.ts`, lines 438 to 452
- **VS Code does the same.** The extension 0.486.0 has the same function and the same pattern in its two copies of the CLI. [src] `dist/spec-node/devContainersSpecCLI.js`, `dev-containers-user-cli/dist/spec-node/devContainersSpecCLI.js`
- The CLI puts its own arguments before `runArgs`. `--userns` is a plain string flag, so the last value wins. `--userns=host` in `runArgs` thus replaces `keep-id`. [src] `singleContainer.ts` line 413, Podman `cmd/podman/common/create.go`, `cmd/podman/containers/create.go` line 242. [inference]
- Zed uses a different test. It adds `--userns=keep-id` when no `runArgs` item starts with `--userns`. It does not look for `--uidmap`. [src] `devcontainer_manifest.rs`, lines 2180 to 2198

### What `--uidmap=0:0:65536 --gidmap=0:0:65536` means

In rootless Podman, the second number is an intermediate ID, not a host ID. Intermediate 0 is your user. Intermediate `n` is your subordinate ID number `n`. [doc] `options/uidmap.container.md`

| Container uid | Intermediate uid | Host uid, with the range `100000:1441792` |
|---|---|---|
| 0 | 0 | 1000 (your user) |
| 1000 (`agent`) | 1000 | 100999 |
| 10001 (proxy) | 10001 | 110000 |
| 10002 (cleanup) | 10002 | 110001 |

**The host uids equal the default mapping for the IDs 0 to 65535. The two modes are not identical:** [inference]

| Point | Default (`--userns=host`) | `--uidmap=0:0:65536` |
|---|---|---|
| User namespace | The container uses the namespace of rootless Podman. [doc] | The container gets a new, nested namespace. [doc] |
| Size | All subordinate IDs, 1,441,793 with your uid. [measured] | 65,536 IDs. |
| Image layers | Used as they are. | Podman makes an ID-mapped copy of the top layer, because this store reports `Supports shifting: false`. [src] `storage/store.go`, `imageTopLayerForMapping`. [measured] |
| With `--userns` | Replaces `keep-id`. | Error: "mutually exclusive". [src] `cmd/podman/containers/create.go` line 237 |
| Zed | Works: Zed sees `--userns`. | Fails: Zed adds `--userns=keep-id`, and Podman stops with the error above. [src] [inference] |

`--gidmap` is optional here. With only one of the two flags, Podman uses the map for both. [doc] `keep-id` makes the same mapped copy as `--uidmap`. [inference]

Result: use `"--userns=host"`. An escape then lands on uid 100999, which owns no host file. This removes the `keep-id` objection of ADR 0006. The ACL for uid 100999 on the BuildKit socket, planned in ADR 0006, is then necessary. The ACLs in `init.sh` must name 110000 and 110001. [repo] [inference]

Container root maps to your user in this mode. The agent must thus never run as root, and `no-new-privileges` must stay. [doc] [inference]

## The devcontainer CLI with Podman

- The CLI runs `<docker-path> -v`. If the output contains "podman", it uses the Podman handling. [src] `src/spec-shutdown/dockerUtils.ts`, lines 309 to 322
- `initializeCommand` runs on the host before the CLI looks for a container. [src] `src/spec-node/configContainer.ts`
- The CLI finds its container with the labels `devcontainer.local_folder` and `devcontainer.config_file`. On Linux the paths must match exactly. A worktree gets its own container. [src] `src/spec-node/utils.ts`
- For a stopped container, the CLI runs `podman start` and does not wait for an event. [src] `singleContainer.ts`, lines 304 to 319
- Rebuild (`--remove-existing-container`) removes only the agent container. It runs after `initializeCommand`. It does not touch the proxy unit. [src] `singleContainer.ts`, lines 294 to 300. [inference]
- With `image` and no `features`, the CLI builds nothing. [src]
- The image command is `bash`. Remove `overrideCommand: false`, so that the CLI adds its keep-alive loop. [src] [inference]
- Version 0.93.0 changes the `--push` and `--cache-from` handling for Podman (PR #1374). The changelog names no fix for the hang. [doc] [issue]

### The hang, #1236

- To create a container, the CLI starts `podman events --filter event=start` and then `podman run`. It waits for the event with no time limit. If `podman events` starts too late, the event is lost. [src] `singleContainer.ts` lines 424 to 434. [issue] https://github.com/devcontainers/cli/issues/1236
- The issue is open. Reports exist for CLI 0.91.0 and 0.92.0, with the `journald` event log. This host also uses `journald`. The last report is from 2026-12-24 and says that the hang is intermittent. [issue] [measured]
- PR #1363 polls for the container after 3 seconds. It is open. [issue] https://github.com/devcontainers/cli/pull/1363
- Workaround: close and reopen VS Code, or stop `devcontainer up` and run it again. A reporter says that VS Code then connects to the existing container. [issue] The lifecycle commands that did not run then run, because the CLI records them in marker files. [src] [inference]

### Features

- `features` need an image build. `podman buildx version` prints `buildah 1.46.0` here, so the CLI takes its BuildKit path with the Podman builder. [src] [measured] [inference]
- Open reports of failed feature builds on Podman: [#11602](https://github.com/microsoft/vscode-remote-release/issues/11602) (a Flatpak VS Code) and [#11032](https://github.com/microsoft/vscode-remote-release/issues/11032) (WSL). [issue]
- The build runs on the host engine, so its network traffic does not go through iron-proxy. The current config uses no features. [inference] [repo]

## VS Code

- **Support:** "Podman version 5+ is mostly compatible with Docker's CLI commands." To use it, set `dev.containers.dockerPath` to `podman`. The same page has a general note: "other Docker compliant CLIs are not officially supported". [doc] https://github.com/microsoft/vscode-docs/blob/98fd20e/remote/advancedcontainers/docker-options.md
- **Scope:** the setting has the scope `application`. It changes each dev container of this VS Code. [src] `package.json` of the extension. A setting for each workspace is an open request, [#8817](https://github.com/microsoft/vscode-remote-release/issues/8817). [issue]
- **Stop:** the default `shutdownAction` for `image` is `stopContainer`. [doc] https://github.com/devcontainers/spec/blob/c95ffee/docs/specs/devcontainerjson-reference.md When the last VS Code session ends, a monitor process runs `podman stop <id>` for the agent only. [src] `dist/shutdown/shutdownMonitorProcess.js`. Today `stopCompose` stops all three services. [repo] Set `"shutdownAction": "none"` to keep the agent. [doc]
- **Rebuild:** the extension calls the bundled CLI with `up --remove-existing-container`. `initializeCommand` thus runs again, and then the CLI makes a new agent. [src] [inference]
- **Extra mounts:** VS Code adds its own `--mount` items when it creates a container, for example the volume `vscode` at `/vscode`. It can also add the Wayland socket. `dev.containers.mountWaylandSocket` is on by default. Set it to `false`: the sandbox does not need the socket. [src] [inference]
- **Open bugs:**
  - [#11879](https://github.com/microsoft/vscode-remote-release/issues/11879): VS Code helper processes collect in a Podman container until it reaches its PID limit. The agent limit is 2048, so this can stop the sandbox. [issue] [repo]
  - [#1236](https://github.com/devcontainers/cli/issues/1236): the hang above. Reports exist with VS Code too. [issue]
  - [#7980](https://github.com/microsoft/vscode-remote-release/issues/7980) ("Podman Hangs") and [#6759](https://github.com/microsoft/vscode-remote-release/issues/6759) ("Podman Usage Improvements") are open. [issue]

## Zed

Set `"use_podman": true` in the user settings. [doc] `docs/src/dev-containers.md`. All other items are from `crates/dev_container/src/devcontainer_manifest.rs` at `v1.33.0`.

| Item | Honored? | Detail |
|---|---|---|
| `runArgs` | Yes | Zed puts them first, before its own arguments. [src] lines 2171 to 2178 |
| `mounts`, `containerEnv` | Yes | As `--mount` and `-e`. [src] lines 2205 and 2272 |
| `initializeCommand` | Partly | It runs before Zed creates or starts a container. It does not run when the container already runs. [src] |
| `workspaceMount` | Yes, always one mount | Without the key, Zed mounts the host checkout. An empty string fails the parse: "mount string missing 'target'". [src] line 2130, `devcontainer_json.rs` lines 87 to 131. [inference] |
| `containerUser` | No | `create_docker_run_command` passes no `-u`. The image user is `root`, so add `"--user=agent"` to `runArgs`. [src] [measured] [inference] |
| Rebuild | No | "Zed does not currently rebuild or reload the container automatically." Remove the container manually. [doc] |

- Zed starts the container with `-d` and does not wait for a Podman event. The hang of #1236 thus does not apply to this path. [src] [inference]
- Zed and the CLI use the same two labels, so each one can use the container of the other. More than one match is an error in Zed. [src]
- [#48483](https://github.com/zed-industries/zed/issues/48483) is open: Zed does not start a stopped Podman container when it reconnects. [issue]

**The workspace mount:** the current design has no host checkout in the container. The CLI and Zed mount the checkout when `workspaceMount` is absent. Give the key a mount that the sandbox needs already, for example the read-only `.git` source of `compose.yaml`. Then no checkout mount appears, and Zed can parse the file. [src] [repo] [inference]

## The proxy as a Quadlet unit

### Start patterns

| Pattern | How | Fit |
|---|---|---|
| **On demand** | `initializeCommand` runs `systemctl --user start iron-proxy.service`. The command does nothing when the unit runs. | Best fit. The tokens are in RAM only after the first use. Zed skips `initializeCommand` when the agent already runs. |
| **At login or boot** | Add `[Install]` with `WantedBy=default.target`. The generator applies it at `daemon-reload`. You cannot use `systemctl enable` on a generated unit. [doc] `podman-systemd.unit.5.md` | Works. With linger, the user manager starts at boot. Linger is on here. The tokens are then in RAM from boot. |
| **Stop when not used** | `StopWhenUnneeded=`, `BindsTo=` and `PartOf=` react to other units. [doc] `systemd.unit(5)` | Does not fit A. The agent is not a unit, so systemd cannot see it. Stop the proxy with `systemctl --user stop`. |

The "Fit" column is [inference].

- **Ready state:** the generated service has `Type=notify`. `Notify=healthy` with `HealthCmd=` delays "started" until the health check passes. `systemctl start` then returns only when the proxy answers. This replaces `depends_on: service_healthy`. [doc] [src] [inference]
- **Restart:** set `Restart=on-failure` in `[Service]`. Quadlet passes the systemd sections to the generated unit. [doc]
- **Boot order:** Quadlet adds a dependency on `podman-user-wait-network-online.service` for user units. `DefaultDependencies=false` in `[Quadlet]` removes it. [doc] Keep it for a start at boot, because `bws` needs the network. [inference]
- **Network unit:** `Network=sandbox.network:ip=10.200.0.2` adds `Requires=` and `After=` on the network unit. A second `Network=` line gives the proxy its way out. [src] `quadlet.go`, `addNetworks`. Set `NetworkName=sandbox`, because the default name has the prefix `systemd-`. [doc] The agent then uses `--network=sandbox:ip=10.200.0.3`. [inference]
- **A changed network file has no effect on an existing network.** Remove the network, or set `NetworkDeleteOnStop=true`. [doc]
- **Limits:** Quadlet has `Memory=` and `PidsLimit=`. It has no key for `--memory-swap` or `--cpus`. Use `PodmanArgs=` for these. [doc]
- **Secrets cleanup:** a unit can replace the container `secrets-cleanup`, with `ExecStopPost=` or `RuntimeDirectory=`. [doc] `systemd.exec(5)`. [inference]

### Credentials

- `LoadCredentialEncrypted=` works in a user unit. The user manager looks in `$XDG_CONFIG_HOME/credstore.encrypted/`. Encrypt the file with `systemd-creds --user`. [doc] `systemd.exec(5)`, `systemd-creds(1)`. The current `bws-token` file is already of this type. [repo] `init.sh`
- **The credential goes to the processes of the unit, not into the container.** Podman 6.2.1 has no code for systemd credentials. [src] [inference]

| Way into the container | Verdict |
|---|---|
| A host script in `ExecStartPre=` reads `$CREDENTIALS_DIRECTORY/bws-token`, runs `bws`, and writes the token files with the ACLs. | Best fit. It is the current `init.sh` in a unit. The upstream iron-proxy image and the uid 10001 stay. `bws` stays out of the container. |
| `Volume=%d/bws-token:/run/secrets/bws-token:ro`, and `bws run` in the container. | Used here before #406 (`git show 5c9d42fc^:.devcontainer/agent/proxy/proxy.container`). It needs an own image with `bws`. Only the unit user can read the file, so uid 10001 cannot. [doc] |
| `podman secret` with `Secret=`. | Avoid. The default driver stores the value unencrypted on disk. [src] `common/pkg/secrets/secrets.go` line 90 |

The verdicts are [inference].

### Traps of an independent lifetime

All items are [inference] from [repo] `init.sh` and `compose.yaml`.

- `init.sh` makes a new CA for each new proxy. A running agent keeps the old `ca.crt`. If the proxy restarts alone, each TLS connection of the agent fails. Make the CA only when it is absent, and keep it until the agent stops.
- `init.sh` asks `docker compose ps` for the state of the proxy. The unit replaces this check.
- The transient timer `sandbox-gh-app-token` can become a normal timer unit with `BindsTo=iron-proxy.service`. It then stops with the proxy.
- `initializeCommand` can start only the unit. If the unit fails, the command must return an error, so that no agent starts.

## Networking

The network is the wall. Internal networks have no default route and no forwarding. [src] netavark `src/network/bridge.rs`

- **ADR 0006 says that Netavark has no `inhibit_ipv4`. An equivalent exists.** Netavark gives the bridge an address only if the network is not internal or has DNS. `Internal=true` with `DisableDNS=true` and no `Gateway=` thus gives a bridge with no address. [src] netavark `src/network/create_config/config.rs` line 63. The containers use fixed IPs, so they need no DNS. [repo]
- The bridges of rootless Podman are in a separate network namespace, not on the host. [src] `rootlessnetns/netns_linux.go`

### The path from the proxy to the k3s API

`policy/agent.yaml` denies `127.0.0.0/8`, `10.0.0.0/8`, `192.168.0.0/16`, `100.64.0.0/10`, `169.254.0.0/16`, `::1`, `fc00::/7` and `fe80::/10`. It does not deny `172.16.0.0/12`. [repo]

| Address of the host | Where it comes from | Result with the deny list |
|---|---|---|
| `169.254.1.2` | `host-gateway` and `host.containers.internal` of rootless Podman. [src] | Denied |
| `fc00::2` | The IPv6 form of the same path. [src] | Denied |
| The LAN address (`10.0.0.0/8` or `192.168.0.0/16`) | DHCP. [measured] | Denied |
| An address in `172.16.0.0/12`, for example `172.31.255.254` | `pasta_options = ["--map-host-loopback", "172.31.255.254"]` in the `[network]` section of `containers.conf`. [doc] `pasta(1)`. [inference] | Allowed |

With the last row, set `AddHost=kubernetes:172.31.255.254` in the proxy unit. The address reaches `127.0.0.1:6443` on the host. Two limits apply. The setting is for all rootless networks of your user. It also opens each host loopback port to each container on a network that is not internal. ADR 0006 has the same consequence. [inference]

## Security

- **crun:** CVE-2026-133553 (GHSA-pr58-cg48-f76c, high) affects crun 0.9 to 1.31. A container that shares a volume can make `tmpcopyup` write to a wrong place. Version 1.32 has the fix. [advisory] https://github.com/containers/crun/releases/tag/1.32 The host has 1.31. [measured]
- **tmpfs:** Podman copies the image content into each tmpfs by default. Add `notmpcopyup` to each `--tmpfs` item. [doc] `options/tmpfs.md`. The tmpfs on `/home/agent/.docker` is in a volume, which is the shape of the advisory. [repo] [inference]
- **seccomp:** the Podman default profile is weaker than the Docker profile. Without `CAP_SYS_ADMIN`, it still allows `unshare`, `clone` with namespace flags, `mount`, `setns` and `keyctl`. Docker blocks these calls. [src] `common/pkg/seccomp/seccomp.json`, moby/profiles `seccomp/default.json`. The agent can thus reach more kernel code. The other side: `nono run --isolate` needs these calls, and [nono-native-devcontainer](nono-native-devcontainer.md) found that the Docker profile blocks them. Use the Docker profile with `--security-opt=seccomp=<file>`, and test it with nono. [inference]
- **nono:** it needs seccomp user notifications, `clone` with `CLONE_FILES`, and `close_range` or `unshare(CLONE_FILES)`. [doc] `troubleshooting.mdx`. The Podman profile allows these calls and the Landlock calls. [src]

## Conditions for design A

1. Upgrade crun to 1.32 or later, when Arch ships it. Until then, `notmpcopyup` on each tmpfs keeps the sandbox away from the code of the CVE. [inference]
2. Put `--userns=host`, `--user=agent`, `--network=sandbox:ip=10.200.0.3`, `--read-only`, `--cap-drop=ALL`, `--security-opt=no-new-privileges`, the limits and each `--tmpfs` with `notmpcopyup` in `runArgs`.
3. Give `workspaceMount` the read-only `.git` source.
4. Optional: use the Docker seccomp profile for the agent and the proxy. It works with both. The owner chose the default profile of Podman on 2026-12-25.
5. Make the network with `Internal=true`, `DisableDNS=true` and no `Gateway=`.
6. Keep the CA when the proxy restarts.
7. Accept the workaround for #1236, or wait for the fix.
8. Move the volumes `sandbox-home` and `sandbox-cache`. Podman has its own store. [inference]

A missing `--network` in `runArgs` gives the agent a normal network with a way out. A check in `lifecycle/` can stop such a container. [inference]

## Local tests

Run on the host on 2026-12-25 with Podman 6.2.1, crun 1.31 and devcontainer CLI 0.92.0. The units were temporary, and the secrets were fake. The proxy was iron-proxy 0.61.0 with a short test policy. "Real image" is the agent image of the running sandbox, with the env, the mounts and the lifecycle scripts of this repo. All results are [measured].

**Design A, with the real image:**

| Check | Result |
|---|---|
| `devcontainer up` starts the proxy unit, waits for the health check, and creates the agent | Pass, about 2.5 s |
| Rebuild (`--remove-existing-container`) | Pass. New container, and the home volume stays. |
| Direct access from the agent to the Internet | Blocked. An allowed host gets 200 through the proxy. |
| `memory.max`, `memory.swap.max`, `cpu.max`, `pids.max` of the agent | Set to 6 GB, 0, 8 CPUs and 2048 |
| Restart of the proxy only, with the secrets unit left active | The running agent keeps its access. |
| Stop of the proxy | The agent has no way out. The token folder stays. The next `devcontainer up` starts the proxy. |
| Restart of the secrets unit (new CA) | TLS fails in the running agent. A stop and `devcontainer up` fixes it. |
| nono with `configs/nono-agent.json` | Pass. It denies a private file and `/run/buildkit`. `git status` works. |

These runs used `--uidmap=0:0:65536 --gidmap=0:0:65536`.

**The final design, with the real image, the real proxy policy, and a stub for `bws`, `systemd-creds` and the GitHub API.** One Quadlet unit runs the proxy. Its `ExecStartPre=` scripts get the secrets. The profiles are the defaults of Podman.

| Check | Result |
|---|---|
| `devcontainer up` with `--userns=host` | Pass. About 4 s from nothing. |
| Host uids | Agent 100999, proxy 110000 |
| Close, Rebuild | The agent works after each one. The home volume stays. |
| SIGKILL or restart of the proxy | The proxy comes back with the same CA (`RuntimeDirectoryPreserve=restart`). The running agent continues. |
| `systemctl --user stop sandbox-proxy` | The timer stops, and the folder is gone. The next `devcontainer up` starts the agent again with the new CA. |
| The script cannot get the secrets | `devcontainer up` stops with an error. No agent starts. |
| Copy of the home volume from Docker with `tar` | Pass. All 154,486 files have the same uid in the container. `tar` skips the sockets. 6 GB took 110 s. |

**Traps that these tests found:**

- `LoadCredentialEncrypted=` in a user unit: a stop during the decrypt leaves `$XDG_RUNTIME_DIR/systemd/temporary-credentials/<unit>`. Each later start then fails with "Failed to set up credentials: File exists" (systemd 262). The scripts call `systemd-creds --user decrypt` instead. The decrypted token then also has a short life.
- `RuntimeDirectoryMode=0700` with an ACL: systemd sets the mode again before each command, and the ACL mask becomes empty. `0750` works.
- `After=<service>` in the timer: `systemd-analyze verify` reports an ordering cycle with `timers.target`.

**With a small test image:**

| Check | Result |
|---|---|
| `--userns=host` in `runArgs` | Pass. It replaces `keep-id`, and the uid map is the default map. |
| `--userns=keep-id` with `--uidmap` | Podman stops: "mutually exclusive". |
| Docker seccomp profile in Podman | Loads. nono starts and denies the same items. `unshare -U` fails. With the Podman profile, `unshare -U` works. |
| Agent to a service on the host or the LAN address | Blocked |
| Memory and process limits under load | Enforced |
| Internal network without `DisableDNS=true` | The proxy cannot resolve external names. |
| Proxy to a host service at `169.254.1.2` | Works when the policy denies only `169.254.169.254/32` and `169.254.170.0/24` in place of `169.254.0.0/16`. It reaches a service on `0.0.0.0`, not one on `127.0.0.1`. |
| Unix socket with an ACL for host uid 100999 | The agent connects. Without the ACL, the BuildKit socket gives `EACCES`. |

**The hang of #1236:** 1 of 9 starts that created a container with the `journald` event log. 0 of 8 with the `file` event log. The sample is too small to call `file` a fix.

**Ways to give a secret to the proxy (uid 10001):**

| Way | Result |
|---|---|
| `LoadCredentialEncrypted=` in a oneshot user unit, `RuntimeDirectory=` and an ACL for host uid 110000 | Works. systemd removes the folder when the unit stops. With `StopWhenUnneeded=yes` on this unit and `BindsTo=` on the proxy, this also occurs after a SIGKILL of the proxy. |
| `LoadCredentialEncrypted=` in the proxy unit and `Volume=%d:/run/secrets:ro` | `Permission denied`. It works with `UserNS=keep-id:uid=10001,gid=10001`, but the proxy is then your host user. |
| `Secret=` with the `shell` driver, which runs a command to get the value | Works. But Podman writes a plain copy to `userdata/secrets/` in its storage, which is on disk (btrfs). The value is fixed when the container is created, so a new GitHub token needs a new container. [inference] |

The final design uses the folder and the ACL of the first way, but not `LoadCredentialEncrypted=`: see the traps above. systemd and Podman have no Bitwarden source, so a short script must still run `bws`. [inference]

## Open questions

- Does Rebuild in VS Code work from start to end with the `runArgs` above?
- Does the leak of #11879 occur with the installed extension?
- Does `--map-host-loopback` in `containers.conf` reach k3s? The k3s service did not listen on port 6443 at the time of the check.

## Not checked

- VS Code and Zed. All tests used the devcontainer CLI.
- The real secrets and a k3s API call.
- Features on Podman 6.2 with a native VS Code. The two open reports use other setups.
- The current Marketplace version of the extension. Only 0.486.0 was read.
- The time and disk space of the ID-mapped image copy.
- The Podman profile against each syscall of the tools in the image.
- "D, proxy only" is a proposal. No source describes this exact setup.
