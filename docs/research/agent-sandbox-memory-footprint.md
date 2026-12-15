# Agent sandbox: memory footprint, Rust tools and the terminal

Question: The agent sandbox container (`.devcontainer/`, service `agent`) uses all of its memory when the owner opens about 5 Herdr agent terminals. Can Rust alternatives make it lean? Can a light terminal such as foot replace "the terminal"? What other bloat can the owner remove from the image?

Research date: 2026-11-29. Local repo state: branch `main` at `d0c1c53` (2026-11-27).

Related: [agent-sandbox-prompt-and-finder](agent-sandbox-prompt-and-finder.md): replaces `starship init` and `fzf --bash` with prmt and skim, and measures the cost of each start.

Related: [sofka-kubernetes-tui](sofka-kubernetes-tui.md): replaces k9s in `infra.toml` with sofka, and gives the upstream RSS benchmark of the two TUIs.

Related: [zed-dev-containers](zed-dev-containers.md): Zed as the editor in place of VS Code. The VS Code server processes are not in this note.

Versions read (all primary sources):

- This repo at `d0c1c53`: `.devcontainer/compose.yaml`, `agent/Dockerfile`, `agent/tools/*.toml`, `configs/*`, `lifecycle/*.sh`, `README.md`, and the host file `/etc/docker/daemon.json`.
- gVisor: the host binary `runsc version release-20261123.1` (this gives the flag defaults). I also read source on `google/gvisor` `master` on 2026-11-29: `runsc/config/config.go`, `runsc/container/container.go`, `runsc/sandbox/sandbox.go`, `runsc/boot/vfs.go`, `runsc/boot/loader.go`, `pkg/sentry/fsimpl/gofer/gofer.go` and `pkg/sentry/pgalloc/pgalloc.go`. I did not record the commit.
- gVisor docs: `gvisor.dev/docs/user_guide/filesystem/` and `gvisor.dev/docs/architecture_guide/resources/`.
- Herdr `master` on 2026-11-29. The newest release is `v0.9.5` (2026-10-14). The image pins `herdr = "0.9"`.
- Claude Code docs at `code.claude.com/docs/en/` (`env-vars`, `tools-reference`, `fullscreen`, `setup`) and issues in `anthropics/claude-code`. The image pins `claude = "2.1"`. I did not find the exact 2.1.x build in the image.
- `QwenLM/qwen-code` `master` on 2026-11-29 (`packages/cli/src/llm.tsx`, `packages/cli/src/utils/relaunch.ts`). The image pins `qwen-code = "0.28"`.
- Plugins: ponytail `v5.3.2` and `microsoft/TokenEconomizer` `HEAD`. Herdr plugins: `pseudovar/herdr-plugin-token-usage` and `persiyanov/herdr-reviewr`.
- Fresh (`sinelaw/fresh`) `master` docs. The newest release is `v0.5.9`. The image pins `0.5`.
- Omarchy `4.5.0` installed at `/usr/share/omarchy` (repo `omacom/omarchy`, branch `quattro`. `basecamp/omarchy` redirects there). foot `1.28.0` is on the host. I read the foot README at codeberg.org/dnkl/foot.
- Biome CLI `v2.6.9` (2026-11-24) and the Biome 2.6 blog post (2026-10-15).
- Docker docs: `docs.docker.com/engine/storage/tmpfs/`.

Evidence tags:

- **[doc]**: an official documentation page or README. A URL is given.
- **[src]**: source code, a manifest or a config file at the version above. File and line are given.
- **[measured]**: a read-only command on the host on 2026-11-29. The command is given.
- **[inference]**: my own conclusion. No source says it.
- **UNVERIFIED**: I found no source.

I started no container and changed no file. The `agent` container was not running at research time.

Related notes: [vm-editor-options.md](vm-editor-options.md) (Fresh and LSP memory in a VM) and [agent-benchmark-low-memory.md](agent-benchmark-low-memory.md) (gVisor density data).

## Answer

1. **The agent container died from the memory limit.** `docker inspect sandbox-agent-1` shows `exited OOMKilled=true exit=137 finished=2026-11-28T20:44:17Z`. [measured]
2. **Image size does not set RAM use.** The image is 4.11 GB on disk. [measured] RAM goes to processes that run, to tmpfs data, and to the gVisor file cache. [doc] [inference]
3. **The large consumer is the agent CLIs, not the tools.** Each pane runs one `claude` process. Claude Code ships as a Bun binary. Issue reports show two idle sessions at 498 MB and 372 MB RSS. [doc] Other reports show idle growth of 400 to 500 MB per minute. [doc] Five sessions can use most of 3 GiB before any other process starts. [inference]
4. **Node heap flags do not limit Claude Code.** Bun treats `--max-old-space-size` as a no-op. [src] One report shows 7.5 GB RSS with `--max-old-space-size=4096` set. [doc]
5. **Rust replacements save little RAM.** Most tools in `tools/*.toml` are already Go or Rust binaries. They use no RAM until they run. [src] Only Fresh starts long-running servers on Node or .NET: `yaml-language-server`, `bash-language-server`, `vscode-json-language-server` and `marksman`. [src] A prior test in this repo measured about 194 MB for all nine language servers together. [measured, prior note] Native replacements exist only in part. They cost features, such as JSON Schema validation. [doc]
6. **foot cannot replace anything inside the container.** foot is a Wayland terminal emulator. It runs on the host. [doc] The image has no terminal emulator. In the container, the terminal is the Herdr server (Rust, with libghostty-vt) and bash. [src] The host already uses foot. Omarchy 4.5.0 lists foot first as its default terminal. [src] [measured] Host terminal memory does not count against the container cgroup. [inference]
7. **The gVisor rootfs overlay is not a factor here.** The default is `--overlay2=root:self`, and `self` is backed by disk, not memory. [doc] [src] The agent root is `read_only: true`, so runsc applies no root overlay at all. [src]
8. **tmpfs and the gVisor page cache do count.** `/tmp` and `/run` are tmpfs with no size limit, and their data counts against `mem_limit`. [doc] [src] `TMPDIR`, the Claude Code temp folder and `MISE_CACHE_DIR` all point to `/tmp`. [src] [doc] gVisor keeps application memory in one memfd, which the host sees as `shmem`. [doc] With `memswap_limit` equal to `mem_limit`, the host kernel cannot swap that memory out. [inference]
9. **qwen-code starts two Node processes for each session.** The parent relaunches itself as a child with a heap limit of 50% of total memory. Under gVisor, total memory is the 3 GiB cgroup limit, so the limit is about 1.5 GiB. [src] `QWEN_CODE_NO_RELAUNCH=1` turns this off. [src]
10. **The levers, ranked by expected saving:** fewer concurrent Claude sessions and restarts of old sessions. Then `CLAUDE_CODE_NO_FLICKER=1`, a size cap on `/tmp`, a higher `mem_limit`, and qwen-code without the relaunch. Last come the Node LSPs in Fresh and a smaller Herdr scrollback. Section 10 gives the evidence.
11. **Disk-only bloat:** These layers add to the pull size. [measured] binutils is 15 MB. The Docker CLI and buildx are 114 MB. qwen-code is part of the 746 MB agents layer. The mise installer layer is 192 MB. These changes shorten the pull. They do not lower RAM. [inference]

## 1. What runs in the agent container

| Item | Value | Source |
| :--- | :--- | :--- |
| Runtime | `runsc-uds` (gVisor). The host daemon adds only `--host-uds=open`. | `compose.yaml:145`, `/etc/docker/daemon.json` [src] |
| Memory | `mem_limit: 3g`, `memswap_limit: 3g` (no swap) | `compose.yaml:154-156` [src] |
| Root filesystem | `read_only: true` | `compose.yaml:150` [src] |
| tmpfs | `[/tmp, /run]`, no size | `compose.yaml:160` [src] |
| Main process | `sleep infinity` | `compose.yaml:149` [src] |
| Temp folders | `TMPDIR: /tmp` (runtime). `MISE_CACHE_DIR=/tmp/mise-cache` (image ENV). | `compose.yaml:191`, `Dockerfile:8` [src] |
| Node flags | `NODE_OPTIONS: --use-system-ca`, for all Node processes | `compose.yaml:188` [src] |
| Entry | `devcontainer exec --workspace-folder . herdr` | `README.md:175` [src] |

The process tree for one session is as follows:

- The host runs foot, then `devcontainer exec`. That runs `docker exec` and enters the container. The devcontainer CLI uses `docker exec` internally. UNVERIFIED for the exact call.
- In the container, the `herdr` client connects to the Herdr server. [doc]
- The Herdr server runs one bash for each pane (`default_shell = "/bin/bash"`, `shell_mode = "login"`). [src] `configs/herdr-config.toml:11-12`
- Each bash loads `mise activate`, `starship init` and `fzf --bash`. [src] `lifecycle/post-start.sh:58-60`. These start short-lived processes at each prompt. They are not resident. [inference]
- The pane then runs `claude` or `qwen`, and maybe `fresh`.

The processes that a Claude Code session starts:

- **MCP servers:** none in the container. All three managed MCP servers are remote `http` servers: draw.io, flux-schema-catalog and GitHub. [src] `configs/managed-settings.json:113-130`. qwen-code uses the same three as `httpUrl`. [src] `configs/qwen-settings.json:138-152`
- **LSP servers:** none. The managed settings turn on only `ponytail` and `tokeneconomizer`. [src] `configs/managed-settings.json:96-99`. Neither plugin declares a language server. [src] (plugin manifests below)
- **Hooks (short-lived):** ponytail runs `node -e …` at `SessionStart`, `SubagentStart` and `UserPromptSubmit`. [src] `ponytail@v5.3.2 hooks/claude-codex-hooks.json`. TokenEconomizer runs `scripts/te-hook`, a shell launcher for Python 3.10+, at `SessionStart`, `UserPromptSubmit`, `PostToolUse`, `PostToolUseFailure`, `Stop` and `SessionEnd`. [src] `TokenEconomizer plugin/hooks/hooks.json`, `plugin/scripts/te-hook`. Each tool call starts one Python process. It ends after the hook. [inference]
- **Herdr plugins:** token-usage is TypeScript on Node 22.18+. Its README says "no background process". [doc] reviewr is Rust. [src]

## 2. Memory accounting under gVisor

### Image size against RAM

The image is 4.11 GB (`docker image ls`). [measured] A file in the image uses RAM only when a process reads it or maps it. [inference] So a smaller image does not by itself lower the RAM use.

### Where gVisor puts memory [doc]

From https://gvisor.dev/docs/architecture_guide/resources/:

- "A single memfd backs all application memory."
- The kernel "accounts it as shmem, not anon". "The anon field in memory.stat will stay low even for a container running a memory-hungry application." Use `memory.current` or `runsc usage <container id>`.
- "All Sentry threads and Sentry memory are subject to a container cgroup."
- A tmpfs at `/tmp` "allocates memory directly from the sandbox memory file."
- "Memory usage statistics within the sandbox (e.g. via proc) are approximations."

The builder (also gVisor) confirms this on the host [measured]: `memory.current` 138530816, `anon` 24850432, `shmem` 44388352 and `file` 103190528. The source is `/sys/fs/cgroup/system.slice/docker-<id>.scope/memory.stat`.

No swap: `memswap_limit` equals `mem_limit` (`compose.yaml:156`). shmem pages need swap before the kernel can reclaim them. So the kernel cannot reclaim application memory that gVisor holds in its memfd. Only gVisor itself can release it. [inference]

### Rootfs overlay: not a factor [doc] [src]

- The `runsc flags` default is `-overlay2 … (default root:self)`. [measured]
- The docs say that `memory` "can bloat up container memory usage as all file data is stored in memory". With `self`, the overlay is "backed by a file within the mount itself". [doc] https://gvisor.dev/docs/user_guide/filesystem/
- `defaultOverlay2()` returns `{rootMount: true, subMounts: false, medium: SelfOverlay}`. [src] `runsc/config/config.go`
- In `initGoferConfs`, `if c.Spec.Root.Readonly { overlayMedium = config.NoOverlay }`. [src] `runsc/container/container.go`
- The agent has `read_only: true`, so its root has no overlay. Writes go only to `/tmp`, `/run` (tmpfs) and the volume `sandbox-home`. [src] [inference]
- Do not set `--overlay2=root:memory`. It would add RAM use. [inference]

### tmpfs

- "If unset, the default maximum size of a tmpfs volume is 50% of the host's total RAM." "Data on a tmpfs mount counts toward the container memory limit." [doc] https://docs.docker.com/engine/storage/tmpfs/
- The gVisor loader sizes tmpfs limits from `--total-host-memory`. [src] `runsc/boot/loader.go` (`tmpfs.SetTotalHostMem`)
- Claude Code writes its own temp files to `os.tmpdir()` on Linux, under `/claude-{uid}/`. `CLAUDE_CODE_TMPDIR` moves them. [doc] https://code.claude.com/docs/en/env-vars
- `TMPDIR=/tmp` and `MISE_CACHE_DIR=/tmp/mise-cache` also write into the tmpfs. [src]
- I did not measure how large `/tmp` grows with 5 sessions. UNVERIFIED.

### gVisor file cache

- For a gofer mount, cached file data lives in the Sentry memory file: "mf is used to allocate memory that caches regular file contents." [src] `pkg/sentry/fsimpl/gofer/gofer.go`
- `InteropModeShared` "inhibits client caching of regular file data". [src] (same file)
- The root mount defaults to `-file-access exclusive`. Other mounts default to `shared`. [measured] (`runsc flags`)
- So the files that processes read from the image (for example Node modules) can stay in the sandbox memfd. Files on the volume `sandbox-home` (the clone) do not stay there. [inference]
- The memory file can evict evictable data. Under `DelayedEvictionEnabled`, it delays eviction until host pressure or an OOM risk. [src] `pkg/sentry/pgalloc/pgalloc.go`. I found no source for the threshold in this setup. UNVERIFIED.

### Total memory as the guest sees it [src]

`createSandboxProcess` passes `--total-memory` as the smaller of host RAM and the cgroup limit. [src] `runsc/sandbox/sandbox.go`. So `os.totalmem()` in the agent returns about 3 GiB. [inference]

## 3. Claude Code per session

| Fact | Source |
| :--- | :--- |
| mise installs `claude` through `aqua:anthropics/claude-code` (the release binary, not npm). | `mise registry` [measured] |
| The native build runs on Bun. Reports name "Bun v1.3.5" and "Bun/WebKit Malloc". | issues #21896, #33453 [doc] |
| Bun accepts `--max-old-space-size` as a no-op. | qwen-code `packages/cli/src/llm.tsx:183-190` [src] |
| Two idle sessions: `ps` RSS 498324 KB and 371756 KB (v2.1.148). Closed. | https://github.com/anthropics/claude-code/issues/61425 [doc] |
| Idle RSS grows 400–500 MB/min and reaches 6–7.5 GB. `NODE_OPTIONS=--max-old-space-size=4096` did not stop it. v2.1.170. Open. | https://github.com/anthropics/claude-code/issues/67433 [doc] |
| Fresh session at 1.77 GB RSS after 22 s. Closed. | https://github.com/anthropics/claude-code/issues/33594 [doc] |
| Minimum hardware: "4 GB+ RAM". | https://code.claude.com/docs/en/setup [doc] |
| `CLAUDE_CODE_NO_FLICKER=1` turns on fullscreen rendering. It "keeps memory usage flat in long conversations". "Only visible messages are kept in the render tree, so memory stays constant regardless of conversation length." | https://code.claude.com/docs/en/fullscreen [doc] |
| `CLAUDE_CODE_TOOL_MEMORY_LIMIT` caps the Bash, PowerShell and Monitor commands of a session with a memory cgroup. "When it can't set the cgroup up, commands run without a cap." | https://code.claude.com/docs/en/tools-reference [doc] |
| `CLAUDE_CODE_WARN_MEMORY_FREE_GIB` warns Claude when available memory falls below N GiB. | https://code.claude.com/docs/en/env-vars [doc] |

- gVisor uses cgroup v1 inside the sandbox by default (`-in-sandbox-cgroup … v1 (default)`). [measured] Thus the tool memory cap may not set up under gVisor. UNVERIFIED.
- The issue numbers come from other hosts and other 2.1.x builds. I did not measure `claude` in this container. UNVERIFIED for this image.
- A prior VM test in this repo measured `claude` with no prompt at about 56 MB of added "used" memory (777 MB against 721 MB). [measured, prior note] `vm-editor-options.md:126-132`. That test did not cover a long session.

## 4. qwen-code per session [src]

- mise installs qwen-code as `npm:@qwen-code/qwen-code`, so it runs on Node 24. [measured] (`mise registry`)
- `getNodeMemoryArgs` sets a target of `Math.floor(totalMemoryMB * 0.5)` and returns `--max-old-space-size=<target>`. [src] `packages/cli/src/llm.tsx:192-217`
- Interactive mode calls `relaunchAppInChildProcess(memoryArgs, …)` and keeps the parent "for in-session restarts". [src] `llm.tsx:914-916`. So each session has two Node processes. [inference]
- `QWEN_CODE_NO_RELAUNCH` stops the relaunch and the heap argument. [src] `llm.tsx:206-208`, `utils/relaunch.ts:125-127`
- Node gives command-line options precedence over `NODE_OPTIONS`. A heap limit in `NODE_OPTIONS` thus does not override the relaunch argument. UNVERIFIED (I did not read the Node docs for this note).

## 5. Herdr

- "one rust binary, no electron". [doc] https://github.com/herdrdev/herdr
- Herdr "keeps terminals running in a background server". [doc] (same page)
- The server embeds `libghostty-vt` (`vendor/libghostty-vt`) and `portable-pty`. [src] https://github.com/herdrdev/herdr/tree/master/vendor
- The default scrollback is `DEFAULT_SCROLLBACK_LIMIT_BYTES: usize = 10_000_000` for each pane. The config key is `[advanced] scrollback_limit_bytes`. [src] `src/config.rs:76`, `src/config/model.rs:1056,1328`
- With 5 panes, the scrollback is at most about 50 MB. [inference]
- A host Herdr server (a different instance under a different load) used 24076 KB RSS (`ps -eo rss,comm`). [measured]
- Under gVisor, Herdr needs `HERDR_PROCESS_DETECTION: child-groups`. [src] `compose.yaml:224-225`, https://github.com/herdrdev/herdr/issues/1982
- Replacing Herdr with another multiplexer saves tens of MB at most. [inference]

## 6. Fresh and the language servers

### Who starts what

- Claude Code starts no LSP (section 1).
- Fresh starts every LSP in `configs/fresh-config.json` (`auto_start: true` on each entry). [src] `configs/fresh-config.json:71-299`
- Fresh is Rust. [src]
- Fresh docs: "auto_start defaults to `false` … This is a deliberate resource choice". The config here sets it to true. [doc] `docs/internal/lsp.md` §5
- Fresh runs "N servers per language", with one handle for each server. [doc] `docs/internal/lsp.md` §2
- The config lists `typos-lsp` under nine languages. Fresh may start one `typos-lsp` for each open language. UNVERIFIED.
- Each running Fresh instance has its own servers. Fresh in two panes means two sets. [inference]
- `gopls` is in the config (`fresh-config.json:78-95`) but not in `lsp.toml`. It does not start. [src] [inference]

Prior measurements in this repo (VM, not gVisor):

- Fresh used 50–85 MB RSS idle, depending on the plugins. [measured, prior note] `vm-editor-options.md:96-102`
- All nine language servers added about 194 MB (721 MB against 527 MB). [measured, prior note] `vm-editor-options.md:126-131`

### Node and .NET servers, and native options

| Server (lsp.toml) | Runtime | Native option | Loss | Source |
| :--- | :--- | :--- | :--- | :--- |
| `yaml-language-server` 2.0 | Node (TypeScript) | Biome 2.6 (Rust): YAML format and lint | Biome has no JSON Schema validation, so no Kubernetes or Flux schema completion. Biome YAML has one lint rule. | https://biomejs.dev/blog/biome-v2-6/ [doc] |
| `vscode-json-language-server` (vscode-langservers-extracted 4.10) | Node | Biome (Rust): JSON and JSONC format and lint | JSON Schema validation and completion. Biome docs do not mention it. | https://biomejs.dev/internals/language-support/ [doc] |
| `bash-language-server` 5.8 | Node (TypeScript, tree-sitter WASM) | `matkrin/bashd` (Go, v0.4.0, 19 stars, ShellCheck built in) or `k8s-1/bashls` (Rust, 12 stars) | Both are young. Feature parity is UNVERIFIED. | `gh repo view` [measured] |
| `marksman` 2026-02-08 | .NET (F#) | `rumdl server` (Rust, lint and format LSP) or `markdown-oxide` (Rust, PKM LSP) | rumdl has no link navigation. UNVERIFIED for markdown-oxide parity. | rumdl README §LSP [doc], `gh repo view` [measured] |
| `taplo`, `just-lsp`, `systemd-lsp`, `typos-lsp`, `ruff`, `ty` | Rust | already native | none | `gh repo view` [measured] |
| `terraform-ls`, `docker-language-server`, `tflint` | Go | already native | none | `gh repo view` [measured] |

- `shellcheck` is Haskell. Each call is short-lived. [inference]
- The Dockerfile already removes TypeScript from vscode-langservers-extracted. [src] `Dockerfile:45-47`

## 7. The terminal question

- foot is "The fast, lightweight and minimalistic Wayland terminal emulator". It is "Lightweight, in dependencies, on-disk and in-memory". In server mode, "one process hosts multiple windows" and the windows "share fonts and glyph cache". [doc] https://codeberg.org/dnkl/foot
- foot needs a Wayland compositor. The container has none, and the image installs no terminal emulator (`Dockerfile:13-16,87-96`). [src] [inference]
- The host already runs foot. Three windows used 23156, 24212 and 30880 KB RSS (`ps -eo rss,comm`). [measured]
- Omarchy 4.5.0 lists `foot.desktop` first in `default/xdg-terminal-exec/hyprland-xdg-terminals.list:3`. The base package list includes `foot` (`install/omarchy-base.packages:47`, line 51 in `omacom/omarchy` `quattro`). The base list has no alacritty or ghostty. [src]
- `xdg-terminal-exec --print-id` returns `foot.desktop`. [measured]
- The host terminal is a host process. It is not in the cgroup `system.slice/docker-<id>.scope`, so it does not count against `mem_limit`. [inference]
- Inside the container, the "terminal" is the Herdr server and its libghostty-vt screens (section 5). foot cannot replace that.

## 8. Tool classification (tools/*.toml)

All Go, Rust and C binaries below use no RAM until a process runs them. [inference]

| File | Native (Go, Rust, C, Haskell) | Runtime-based | Source |
| :--- | :--- | :--- | :--- |
| `runtimes.toml` | uv (Rust) | node 24, python 3.13 | `runtimes.toml:2-4` [src] |
| `agents.toml` | herdr (Rust) | claude (Bun binary), qwen-code (Node) | `agents.toml:2-4`, `mise registry` [measured] |
| `dev.toml` | just, fd, prek, ruff, ty, starship, fresh (Rust). yq, gitleaks, yamlfmt, shfmt, fzf (Go). jq (C). | none | `dev.toml` [src], `gh repo view` [measured] |
| `infra.toml` | flux9s (Rust). kubectl, helm, kustomize, k9s, terragrunt, terraform, flux2, flate, flux-schema, crane (Go). | none | `infra.toml` [src], `gh repo view` [measured] |
| `lsp.toml` | see section 6 | yaml-language-server, bash-language-server, vscode-langservers-extracted (Node). marksman (.NET). | `lsp.toml` [src] |

These components need Node or Python, so the image must keep both runtimes:

- The ponytail hooks use `node -e`. [src]
- The token-usage plugin needs Node 22.18 or later. [doc]
- TokenEconomizer needs Python 3.10 or later. [src]
- qwen-code and the three Node LSPs run on Node. [src]

## 9. Disk-only bloat (no RAM effect)

Layer sizes come from `docker history` of the pinned image. [measured] The COPY order is from `Dockerfile:98-102`.

| Layer | Size | Note |
| :--- | :--- | :--- |
| infra tools | 762 MB | Remove a tool only if the agent never uses it. |
| agents (claude, qwen-code, herdr) | 746 MB | If qwen-code is unused, remove it (`agents.toml:3`) and the three `OPENAI_*` lines (`compose.yaml:175,222-223`). |
| lsp | 328 MB | See section 6. |
| runtimes | 298 MB | Node `include` is already removed (`Dockerfile:29`). |
| dev | 204 MB | |
| mise installer RUN | 192 MB | The cause of this size is UNVERIFIED. |
| apt base packages | 124 MB | |
| docker-ce-cli + buildx | 114 MB | The agent builds with buildx (`Dockerfile:90-96`). Keep these. |
| binutils | 15 MB | `Dockerfile:87-89`. No comment gives its purpose. UNVERIFIED which tool needs it. |
| home skeleton (mv) | 49 MB | `Dockerfile:118-121` |

## 10. Levers ranked by expected RAM saving

| Rank | Lever | Evidence | Saving |
| :--- | :--- | :--- | :--- |
| 1 | Run fewer concurrent `claude` sessions. Restart a session when its RSS grows. | Section 3: 372–498 MB idle per session, growth up to GB [doc] | The largest. Hundreds of MB per session. [inference] |
| 2 | Set `CLAUDE_CODE_NO_FLICKER=1` in `compose.yaml` `environment`. | "keeps memory usage flat in long conversations" [doc] | Stops growth from long transcripts. It does not fix native leaks. [inference] |
| 3 | Raise `mem_limit` and `memswap_limit` (for example 5g). | Host: 13682 MB total, 6955 MB available with the agent stopped (`free -m`) [measured]. README assumes 3 GB for the agent (`README.md:132`). [src] | +2 GB headroom. [inference] |
| 4 | Cap the tmpfs: `/tmp:size=512m`. Or move `CLAUDE_CODE_TMPDIR` and `MISE_CACHE_DIR` to the volume. | Section 2, tmpfs [doc] [src] | Bounds `/tmp`. The actual size is UNVERIFIED. |
| 5 | qwen-code: set `QWEN_CODE_NO_RELAUNCH=1`, or remove it. | Section 4 [src] | One Node process per qwen session. Size is UNVERIFIED. |
| 6 | Fresh: run one Fresh instance. Set `auto_start: false` for unused languages. Drop or replace the Node and .NET LSPs. | Section 6 [doc] [measured, prior note] | Up to about 194 MB per Fresh instance. [inference] |
| 7 | Herdr: lower `[advanced] scrollback_limit_bytes`. | Section 5 [src] | Up to about 10 MB per pane. [inference] |
| 8 | Set `CLAUDE_CODE_TOOL_MEMORY_LIMIT` so a runaway build cannot kill all sessions. | [doc] | Containment, not a saving. It may not work under gVisor. UNVERIFIED. |
| none | `--overlay2` change | The root is read-only, so there is no overlay. [src] | 0 |
| none | A different host terminal | Host process [inference] | 0 for the container |
| none | Rust replacements for Go or Rust CLIs | They are not resident. [inference] | 0 |

## 11. Measurement method

On the host (exact numbers):

```shell
id=$(docker inspect -f '{{.Id}}' sandbox-agent-1)
c=/sys/fs/cgroup/system.slice/docker-$id.scope
cat $c/memory.current $c/memory.peak
grep -E '^(anon|file|shmem|kernel) ' $c/memory.stat   # shmem = gVisor application memory
cat $c/memory.events                                  # oom_kill counter
docker stats --no-stream sandbox-agent-1              # subtracts inactive file cache
docker inspect -f '{{.State.OOMKilled}}' sandbox-agent-1
```

- The cgroup path and the `shmem` split work for the builder today. [measured] gVisor recommends `memory.current`. [doc]
- `sudo runsc --root <docker runsc root> usage --full <id>` gives memory by category. [doc] (`runsc help`: "Usage shows application memory usage across various categories in bytes"). The root folder under `/run/docker/` was permission-denied, so I could not confirm the path. UNVERIFIED.

In the container (relative ranking only):

```shell
ps -eo rss,pid,args --sort=-rss | head -20    # approximations under gVisor [doc]
df -h /tmp /run                               # tmpfs bytes, which count against mem_limit
du -sh /tmp/* 2>/dev/null | sort -h | tail
```

- gVisor says proc statistics "are approximations". [doc]
- The in-sandbox cgroupfs is v1 by default. `/sys/fs/cgroup/memory.stat` (a v2 file) may be missing. UNVERIFIED.

Test plan: sample `memory.current` and `ps` every 60 s. Start with no panes, then 1, 3 and 5 `claude` panes, then Fresh with files open. Record MiB for each added pane, as [agent-benchmark-low-memory.md](agent-benchmark-low-memory.md) suggests for density. [inference]

## 12. Open items

- The RSS of `claude` 2.1.x in this image under gVisor. UNVERIFIED.
- How fast `/tmp` grows with 5 sessions. UNVERIFIED.
- When gVisor evicts its file cache of image files under the 3 GiB limit. UNVERIFIED.
- Whether `CLAUDE_CODE_TOOL_MEMORY_LIMIT` can create its cgroup in gVisor. UNVERIFIED.
- Whether Fresh shares one `typos-lsp` across languages. UNVERIFIED.

## Sources

- gVisor resource model: https://gvisor.dev/docs/architecture_guide/resources/
- gVisor filesystem: https://gvisor.dev/docs/user_guide/filesystem/
- gVisor source: https://github.com/google/gvisor (`runsc/config/config.go`, `runsc/container/container.go`, `runsc/sandbox/sandbox.go`, `runsc/boot/loader.go`, `pkg/sentry/fsimpl/gofer/gofer.go`, `pkg/sentry/pgalloc/pgalloc.go`)
- Docker tmpfs: https://docs.docker.com/engine/storage/tmpfs/
- Herdr: https://github.com/herdrdev/herdr, issues #1982, #6180
- Claude Code docs: https://code.claude.com/docs/en/env-vars, https://code.claude.com/docs/en/tools-reference, https://code.claude.com/docs/en/fullscreen, https://code.claude.com/docs/en/setup
- Claude Code issues: https://github.com/anthropics/claude-code/issues/61425, /67433, /33594, /33453, /21896
- qwen-code: https://github.com/QwenLM/qwen-code (`packages/cli/src/llm.tsx`, `packages/cli/src/utils/relaunch.ts`)
- ponytail v5.3.2: https://github.com/DietrichGebert/ponytail
- TokenEconomizer: https://github.com/microsoft/TokenEconomizer
- token-usage plugin: https://github.com/pseudovar/herdr-plugin-token-usage
- Fresh: https://github.com/sinelaw/fresh (`docs/internal/lsp.md`)
- Biome: https://biomejs.dev/blog/biome-v2-6/, https://biomejs.dev/internals/language-support/
- foot: https://codeberg.org/dnkl/foot
- Omarchy: https://github.com/omacom/omarchy (branch `quattro`) and `/usr/share/omarchy` 4.5.0
- Bash LSP options: https://github.com/matkrin/bashd, https://github.com/k8s-1/bashls
- Markdown LSP options: https://github.com/rvben/rumdl, https://github.com/Feel-ix-343/markdown-oxide
