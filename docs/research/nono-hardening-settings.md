# nono hardening settings for the agent sandbox

Question: which more settings in `.devcontainer/configs/nono-agent.json` (or around it) make the agents (Claude Code, Qwen Code) safer in this sandbox, and why?
Source: tests in the running agent container on 2026-12-09, with nono 0.83.0 on kernel 7.3.6, inside the live `nono run` of the agent. `nono setup --check-only`, `nono profile schema`, `nono run --help`. Kernel `Documentation/userspace-api/landlock.rst` at torvalds/linux `c0aa8acd` (2026-11-19): https://raw.githubusercontent.com/torvalds/linux/master/Documentation/userspace-api/landlock.rst . nono docs at tag `v0.83.0`: https://raw.githubusercontent.com/nolabs-ai/nono/v0.83.0/docs/cli/internals/landlock.mdx and `security-model.mdx`. nono release notes: https://api.github.com/repos/nolabs-ai/nono/releases . CPython 3.13 docs: https://raw.githubusercontent.com/python/cpython/3.13/Doc/reference/import.rst (section "Cached bytecode invalidation") and `Doc/using/cmdline.rst` (`PYTHONPYCACHEPREFIX`).
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): the first spike, on kernel 6.12. This note repeats the probes on kernel 7.3 and adds the shared-cache escape.
Related: [nono-enforcement-and-network](nono-enforcement-and-network.md): the enforcement model. This note adds the Landlock ABI levels after V6.
Related: [nono-tcp-port-rules](nono-tcp-port-rules.md): the `connect_port` rule, tested again here.

## Answer

The profile already blocks most direct attacks. The largest gap is not in nono: it is the files that the agent can write and that your own processes later load or run outside nono.

1. **Do now:** give the agent its own caches. `PYTHONPYCACHEPREFIX`, `~/.cache/uv`, `TF_PLUGIN_CACHE_DIR` and `~/.npm` are shared by the agent and your shell. A planted `.pyc` in the shared prefix runs in your shell. [measured]
2. **Decide:** the agent can write `prek.toml`, `.git/config`, `justfile` and `.vscode/` in the clone. Your `git commit`, `git status`, `just` and VS Code read them outside nono. nono cannot protect a file inside a granted folder. [measured]
3. **Keep:** the current profile settings. Each one is enforced on this kernel. `signal_mode: "allow_same_sandbox"` also makes nono refuse to start on a kernel below Landlock V6. [measured] [doc]
4. **Nothing to set yet:** Landlock V7 to V11 (audit flags, TSYNC, pathname Unix sockets, UDP, `no_new_privs` flag). The kernel has them. nono 0.83.0, the latest release, detects them but enforces V6 only. [measured] [doc]

## Kernel and nono level

`nono setup --check-only` on this host: [measured]

- "Kernel reports Landlock ABI V11; this nono build recognises up to V10".
- "Enforcing Landlock V6 access rights and scopes".
- Detected, "not yet enforced by nono": audit logging flags, all-thread enforcement (TSYNC), pathname Unix socket control (ResolveUnix), UDP network filtering.
- nono v0.83.0 (2026-12-03) is the latest release. A release note says "detect Landlock ABI up to V9, keep enforcement at V6" (PR #2217). [doc]

Landlock ABI levels after V6, from the kernel docs: [doc]

| ABI | Adds |
|---|---|
| 7 | Audit log flags `LANDLOCK_RESTRICT_SELF_LOG_*` |
| 8 | `LANDLOCK_RESTRICT_SELF_TSYNC`: enforce on all threads |
| 9 | `LANDLOCK_ACCESS_FS_RESOLVE_UNIX`: connect to pathname Unix sockets |
| 10 | `LANDLOCK_ACCESS_NET_BIND_UDP`, `LANDLOCK_ACCESS_NET_CONNECT_SEND_UDP`; quiet rule flag |
| 11 | `LANDLOCK_RESTRICT_SELF_NO_NEW_PRIVS` |
| 12 | Capability and namespace rules. Not in kernel 7.3. |

- Ptrace: "the tracee must be in a sub-domain of the tracer". Sensitive `/proc/<pid>` files follow the same rule. [doc] kernel docs
- On an older kernel "core filesystem sandboxing still works", and some features are missing. [doc] nono `landlock.mdx`
- `signal_mode: "allow_same_sandbox"` "requests signal scoping and fails closed if the kernel cannot enforce it". Signal scoping is V6. So this profile does not start below V6, and V6 includes the TCP rules of V4. [doc] [inference]

## Live probes in the agent sandbox

Each probe ran inside the live `nono run -s --profile /run/sandbox/configs/nono-agent.json --allow-cwd -- claude`. [measured]

| Probe | Result |
|---|---|
| Write `~/.bashrc`, `~/probe` | `EACCES` |
| Read `~/.ssh`, `~/.config`, `~/.vscode-server`, list `/`, list `/run` | `EACCES` |
| Read `~/.local/state/mise` | allowed; write `EACCES` |
| Read `/etc/passwd`, `/run/sandbox/configs` | allowed |
| Run a script or an ELF that the agent wrote in `/tmp/agent` or the scratchpad | `EACCES` (exit 126) |
| `kill -0` on pid 1, your bash, Herdr, VS Code | `EPERM` |
| `/proc/<pid>/environ`, `/proc/<pid>/cwd` of those | `EACCES` |
| `/proc/<pid>/cmdline` of those | readable |
| Connect to 8 pathname Unix sockets: Herdr, VS Code git, X11, nono supervisor sockets | `EACCES` each |
| Bind an abstract Unix socket | `EACCES` |
| TCP connect to the proxy `10.200.0.2:18080` | OK |
| TCP connect to `10.200.0.2:18083`, `127.0.0.11:53` | `EACCES` |
| TCP bind and listen on `127.0.0.1:0` | `EACCES` |
| Create a UDP, UDP6, raw ICMP, ping, netlink, packet, vsock or SCTP socket | `EPERM` |
| DNS lookup of `github.com` | fails; the proxy resolves names |
| `io_uring_setup`, `unshare(CLONE_NEWUSER)`, `bpf`, `perf_event_open` | `EPERM` |
| Host sysctl `dev.tty.legacy_tiocsti` | `0`: TIOCSTI is off for all |
| `/sys/fs/cgroup` | read-only mount |
| A file deny inside the clone, for example `.git/config` | nono refuses to start: "Landlock deny-overlap is not enforceable on Linux" |

## Escape 1: shared caches

`compose.yaml` sets `PYTHONPYCACHEPREFIX=/home/agent/.cache/pycache` for the whole container, and the profile grants that folder to the agent. With a prefix, Python reads `.pyc` files from the mirror tree "instead of in `__pycache__`". Python checks a `.pyc` only against "the source's last-modified timestamp and size". [doc] CPython docs

Test with files in the scratchpad: a `.pyc` with a different body and the timestamp and size of the source ran in place of the source. Output: `PLANTED pyc ran`. [measured]

So a prompt-injected agent can plant a `.pyc` for a module that your shell imports. Your next Python program outside nono runs it with your rights. This includes the Docker socket that the branch `sandbox/buildx-builder` adds. [inference]

The same class, not tested: [inference]

- `~/.cache/uv`: your `uv` uses the same cache folder.
- `TF_PLUGIN_CACHE_DIR`: provider binaries. The lock file is in the clone, so the agent can change both.
- `~/.npm`: `npx` runs packages from `~/.npm/_npx`.

The profile already does this right for prek: `PREK_HOME` gives the agent its own folder. [repo]

## Escape 2: files in the clone

The agent has write access to the clone. nono cannot deny one file under a granted folder (see the probe). Your tools read these files outside nono: [measured] [repo]

- `prek.toml`: your `git commit` runs the read-only hook, which runs `prek hook-impl`, and prek runs the `repo = "local"` entries of `prek.toml`.
- `.git/config`: keys such as `core.fsmonitor`, `core.pager`, `filter.*`, `diff.external` and `url.*.insteadOf` run or redirect commands in your `git`. The env `core.hooksPath` covers hooks only.
- `justfile`, `.vscode/settings.json`, `.vscode/tasks.json`.

## Recommendations

| # | Setting | Threat in this sandbox | Cost | Verdict |
|---|---|---|---|---|
| 1 | `environment.set_vars`: `PYTHONPYCACHEPREFIX`, `UV_CACHE_DIR`, `TF_PLUGIN_CACHE_DIR`, `NPM_CONFIG_CACHE` to agent-only folders, for example `$HOME/.cache/agent/<tool>`. Grant those, and remove the grants of the shared folders. Clear the old shared folders once. | Code execution in your shell through a planted cache entry | One cache rebuild; more disk | Do |
| 2 | Run the read-only git hooks in nono: `configs/git-hooks/*` call `nono run --profile <hooks profile> -- prek hook-impl ...` | Your commit runs agent commands from `prek.toml` | Hooks start about 150 ms slower; a hooks profile to keep | User decision |
| 3 | `.git/config`: read-only bind mount, or env overrides of the worst keys in your shell | Your `git` runs agent commands | Read-only: `git config` and `git push -u` fail for you too. Env: covers only the keys you list | User decision |
| 4 | `environment.deny_vars`: `HERDR_SOCKET_PATH`, `VSCODE_*`, `SSH_AUTH_SOCK`, `DOCKER_HOST` | Hints to sockets. The connect is already denied | Low; test Claude and Qwen | Optional |
| 5 | `NONO_NO_UPDATE_CHECK=1` in `compose.yaml` | An outbound call that fails anyway | None | Optional |
| 6 | `security.session_socket_auth: true` | Another nono session connects to the supervisor socket. The connect is already denied by mediation | Not tested | Optional, low value |

Already on. Keep: [measured]

- `linux.af_unix_mediation: "pathname"`: 8 of 8 outer sockets denied. It uses seccomp user notification, and a multi-threaded process can race an allowed connect (see [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md)). Landlock V9 `RESOLVE_UNIX` would close the race when nono enforces it.
- `security.signal_mode: "allow_same_sandbox"`: outer signals denied, and the profile fails closed below V6.
- `ipc_mode` default `shared_memory_only`: abstract Unix sockets scoped.
- `network.connect_port: [18080]`: other TCP ports and listening denied.
- The static seccomp filter of nono: UDP, raw, netlink, packet and vsock sockets denied.
- No exec right on writable grants: a file that the agent writes cannot run. An interpreter can still run it (`python3 x.py`, `sh x.sh`).
- Capability elevation off: no approval prompt can widen access.
- The audit trail: the wrapper uses `-s`, not `--no-audit`. The agent cannot read `~/.local/state/nono`.
- `process_info_mode` default `isolated`: `environ` and `cwd` of outer processes denied. `cmdline` stays readable; no secret is passed in a command line in this sandbox.

Not worth it, or not possible:

- `linux.isolate` (net, ipc, mounts): it needs a user namespace. Docker's default seccomp profile refuses `unshare` (`EPERM`), and "nono exits; it never downgrades". It would need a weaker container seccomp profile. [measured] [doc]
- `--memory`, `--max-processes`: they need a writable cgroup v2. The container mounts it read-only. The container limits apply instead. [measured] [doc]
- `linux.sandbox_policy: "landlock"`: the fail-closed signal mode already forces V6, which includes the TCP rules. [inference]
- The nono proxy and `allow_domain`: iron-proxy already filters by host, method and path. [repo]
- ABI 7 to 11 features: no profile key, because nono 0.83.0 does not enforce them. Check each new nono release. [doc]

Covered elsewhere: the branch `sandbox/buildx-builder` adds explicit denies for `~/.docker`, `~/.config/docker` and the Docker socket. [repo]

## Not checked

- If `uv`, `terraform` and `npx` accept a changed cache entry. Only the Python case was tested.
- `session_socket_auth` with Claude and Qwen in parallel.
- Hosts that the proxy blocked: `docs.kernel.org`, `nono.sh` and `docs.python.org` gave a refusal or `403`. The same texts were read from the source repositories on GitHub.
