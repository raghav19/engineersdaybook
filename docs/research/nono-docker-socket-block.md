# How the agents are kept from a host Unix socket (Docker, BuildKit)

Question: which mechanism stops an agent in nono from connecting to a pathname Unix socket such as the Docker socket? Is the block enforced by the kernel, and what happens on an older kernel?
Source: the Linux source at the tags `v7.0`, `v7.1` and `v7.3` (`include/uapi/linux/landlock.h`, `Documentation/userspace-api/landlock.rst`, `security/landlock/syscalls.c`, `include/uapi/linux/seccomp.h`) on https://github.com/torvalds/linux . The nono source at the tag `v0.83.0` and at `main` (`crates/nono/src/sandbox/linux.rs`) on https://github.com/nolabs-ai/nono . Tests in the running agent container on 2026-12-09: kernel 7.3.6, nono 0.83.0. nono issue #2080 and PR #2391, read on 2026-12-09. The Docker docs: https://docs.docker.com/reference/api/engine/version/v1.57/#section/Authentication , https://docs.docker.com/engine/security/rootless/uid-gid-mapping/ . go-containerregistry `v0.22.1` (`cmd/crane/cmd/push.go`, `pkg/v1/tarball/image.go`).
Related: [nono-deny-and-buildx-builder](nono-deny-and-buildx-builder.md): the earlier builder design. The final design is host BuildKit through the buildx remote driver. The `filesystem.deny` facts there still hold.
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): it says that the Unix socket check uses seccomp user notification and that a multi-threaded process can race it. This note gives the kernel source for that limit and the Landlock fix.
Related: [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): uses the same rootless UID mapping. nono likely runs in a rootless container with the default seccomp profile; spike S4 checks it (2026-12-19).
Related: [nono-native-devcontainer](nono-native-devcontainer.md): on 2026-12-25, issue #2080 and PR #2391 are still open, and nono 0.84.0 is the latest release.
Related: [nono-native-devcontainer](nono-native-devcontainer.md), section 12: a mount mask (`linux.isolate.mounts` with `extra_masks`) stops the socket race. The race got 0 hits in 3,000 tries with the mask, and 20 in 78 without it.

## Answer

nono 0.83 blocks the connect with its seccomp user-notification check (`linux.af_unix_mediation: "pathname"`), not with Landlock. The live result is `EACCES` for each socket that the profile does not grant. This stops normal and accidental use.

The check is not a security boundary. The kernel says a user-notification check cannot be a security policy, because a second thread can change the socket path after the supervisor reads it. This is now proven here, not theoretical: a two-process mmap race in this sandbox (kernel 7.3, nono 0.83) won about 25% of the time. So a deliberate program can reach an ungranted socket, such as the buildkit or docker socket.

The fix is kernel-enforced Landlock ABI 9 (Linux 7.1), `LANDLOCK_ACCESS_FS_RESOLVE_UNIX`. It is planned upstream in nono: issue #2080 (open, https://github.com/nolabs-ai/nono/issues/2080) and PR #2391 (open, https://github.com/nolabs-ai/nono/pull/2391). Adopt it on a nono upgrade, then run the live connect test again. For a high-risk build, nono's own advice is an outer VM.

A small wrapper inside nono that adds this Landlock right worked in a live test. The user rejected it: no custom code. Its evidence stays below.

## Facts

- `LANDLOCK_ACCESS_FS_RESOLVE_UNIX` (bit 16) "restricts both calls to connect(2) as well as calls to sendmsg(2) with an explicit recipient address". It applies "only to connections to UNIX server sockets which were created outside of the newly created Landlock domain". A denial "returns an EACCES error". "This access right is available since the ninth version of the Landlock ABI." [src] `landlock.h` at `v7.3`
- `landlock_abi_version` is 8 at `v7.0` and 9 at `v7.1`. The header at `v7.0` has no `RESOLVE_UNIX`. So the minimum kernel is Linux 7.1. [src] `syscalls.c`, `landlock.h`
- Before ABI 9, Landlock has no right for a connect to an existing socket. `MAKE_SOCK` covers only the create. [src] `landlock.rst`, section "Pathname UNIX sockets (ABI < 9)"
- This host reports Landlock ABI 11 (kernel 7.3.6). [measured] `landlock_create_ruleset(NULL, 0, LANDLOCK_CREATE_RULESET_VERSION)`
- nono 0.83 sets `MAX_ENFORCED_ABI = ABI::V6`. It lists "Pathname UNIX socket control (ResolveUnix)" as not yet enforced. `main` (2026-12-09) has the same value. v0.83.0 is the latest release. [src] `linux.rs` lines 415 to 492
- nono routes `connect`, `bind`, `sendto` and `sendmsg` to `SECCOMP_RET_USER_NOTIF`. Its supervisor reads the address from `/proc/PID/mem` and answers with `SECCOMP_USER_NOTIF_FLAG_CONTINUE`. The source has a "TOCTOU Warning" on that read. [src] `linux.rs` lines 1797 to 3346
- The kernel header on `SECCOMP_USER_NOTIF_FLAG_CONTINUE`: "the seccomp notifier _cannot_ be used to implement a security policy". It also says that a newer `SECCOMP_RET_USER_NOTIF` filter on the same syscall takes precedence over an earlier one. [src] `seccomp.h` at `v7.3`, lines 85 to 107
- **Proven race.** A live two-process mmap race in this sandbox (kernel 7.3, nono 0.83): 535,000 `connect()` attempts in 5.0 s gave 126,928 allowed (granted path), 274,474 `EACCES` (blocked), and 133,598 `ENOENT`. The `ENOENT` count is the race wins, about 25%: nono replied `CONTINUE` for the granted path, and the kernel then resolved the ungranted target path (which did not exist, so `ENOENT`). A real ungranted socket would connect instead. [measured]
- nono's own docs and issue #2080 call this a "check-then-use limitation". The fix is kernel-enforced `LANDLOCK_ACCESS_FS_RESOLVE_UNIX` (ABI 9), opt-in and layered on the existing seccomp check. Prototype branch `basecamp/nono` `landlock-abi-9`, gated by NEP-0004. ABI detection: PR #2217 (closed) and PR #2391 (open). For a high-risk sandbox, the interim nono recommendation is an outer VM. [doc] nono #2080, read 2026-12-09
- Live, in nono alone: a connect to the granted `/tmp/agent/cc-socks/<pid>.sock` works. A connect to the Herdr socket, a `vscode-ipc-*.sock`, the VS Code `ssh-agent.sock`, `vscode-git-*.sock` and `/tmp/.X11-unix/X0` gives errno 13 (`EACCES`). `stat` on these paths works. [measured]
- Rejected option, live, with a wrapper inside nono that handled `RESOLVE_UNIX` with no allow rule: the same granted `cc-socks` socket gives errno 13. A socket that the wrapped process binds itself connects. nono allows the first connect, so the `EACCES` came from Landlock in the kernel. The wrapper added about 47 ms. It also blocked the sockets of other agent sessions and of the nono URL opener. [measured]
- A process in the session has no socket fd from its parent: `/proc/self/fd` holds only 0, 1, 2 and the `ls` fd, with and without the wrapper. `DOCKER_HOST` is only a path. [measured]
- `nono run` does not start inside a nono session: the audit folder is denied. [measured]
- For the wrapper, `uv run --script` failed in nono: "Failed to initialize cache at /home/agent/.cache/uv". nono grants only folders that exist at its start. [measured]
- The Engine API: "Authentication for registries is handled client side." The client sends it as the `X-Registry-Auth` header, for example to `POST /images/(name)/push`. [doc] Engine API v1.57
- Rootless Docker: "container UID 0 is mapped to the host UID of the user running rootless Docker (the result of `id -u`); container UID n (for n >= 1) is mapped to subuid + (n - 1)". [doc] UID/GID mapping
- `crane push FILE` loads a file as a docker-style tarball with `tarball.ImageFromPath(path, nil)`. That needs a `manifest.json` with exactly one image: "tarball must contain only a single image". A directory is read as an OCI layout, and `--index` pushes an index. [src] go-containerregistry `v0.22.1`
- The devcontainer CLI passes `--env-file` only when `dockerComposeFile` is an empty list. It passes no `--project-directory`. So Compose reads `.env` next to the first compose file. [src] https://github.com/devcontainers/cli `src/spec-node/dockerCompose.ts` at `main` [inference] for the Compose default.

## Not checked

- What `docker save` writes with the containerd image store of Docker 29, and whether `crane push` takes it. Check on the host: `docker save -o x.tar <ref> && crane push x.tar <ref> && crane manifest <ref>`.
