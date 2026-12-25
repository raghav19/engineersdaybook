# Zed and the agent sandbox dev container

Question: Can Zed open the agent sandbox (`.devcontainer/`) the way VS Code does? The config uses Compose, a workspace that is a clone in a volume, an `initializeCommand` on the host, and an egress proxy.
Research date: 2026-12-09. Zed `v1.32.0` (released 2026-12-09). This repo at `86e8d9e`.
Source: the Zed docs page `docs/src/dev-containers.md` and the crates `dev_container` and `remote` in `zed-industries/zed` at tag `v1.32.0`, read from `raw.githubusercontent.com`. Also the live pages `zed.dev/docs/dev-containers` and `zed.dev/docs/remote-development`, read on 2026-12-09 after the user allowed `zed.dev` in the proxy.
Related: [podman-quadlet-devcontainer](podman-quadlet-devcontainer.md): adds the Podman path of Zed `v1.33.0`: `use_podman`, `runArgs`, `workspaceMount` and the missing `containerUser` (2026-12-25).

Evidence tags: [doc] the docs say it. [src] the code says it. [measured] I ran a read-only command in the sandbox. [inference] my own conclusion. UNVERIFIED: no source and no test.

## Answer

0. **Limit: Zed `v1.32.0` cannot open a dev container on an SSH host.** Zed builds the dev container with the local `docker` and the local disk. It skips the prompt for a project that is not local. [src] The feature request #59500 is open. Two PRs that added it (#62680, #65198) closed with no merge. [src] This does not block the owner: VS Code and Docker run on the same machine (the owner, 2026-12-09). `.devcontainer/README.md` "Edit in VS Code" still describes a headless VM with Remote - SSH.
1. **Zed can likely open this config with no change, on the machine that runs Docker.** It parses every key that `.devcontainer/devcontainer.json` uses. It runs `initializeCommand` on the local machine first. It honors `name: sandbox`, so it uses the same Compose project as VS Code. [src] I did not run it. [inference]
2. **Zed uses the pinned image as it is.** A Compose service with an `image` and no `features` gets no extra build. [src]
3. **The proxy does not block the Zed server install.** Zed first downloads its server in the container with `curl` or `wget`. When that fails, it downloads the server on the host and copies it in with `docker exec`. [src]
4. **Two gaps can break the experience.** `customizations.zed` takes only `extensions`, not settings. [src] Zed settings for the server go in `~/.config/zed/settings.json` in the container. [doc] The Zed server downloads language servers in the container through the proxy variables of the container. [doc] The allow list has GitHub and `registry.npmjs.org`. [src] Whether each language server needs another host is UNVERIFIED.
5. **The memory saving is UNVERIFIED.** The language servers stay the same processes, for example `yaml-language-server` on Node. The saving can come only from the VS Code server processes and the VS Code window. [inference]

## Facts

- Requirements: Docker or Podman on `PATH`. The project must have `.devcontainer/devcontainer.json`. Zed shows a prompt "Open in Container", or you use "Project: Open Remote". [doc] https://github.com/zed-industries/zed/blob/v1.32.0/docs/src/dev-containers.md
- Known limitation: a change to `devcontainer.json` does not rebuild or reload the container. Remove the container and open the project again. The feature "is still in development". [doc] same page.
- `customizations.zed.extensions` installs extensions. "these extensions will exist on your local Zed instances as well." [doc] same page. The struct `ZedCustomization` has only the field `extensions`. [src] `crates/dev_container/src/devcontainer_json.rs` lines 195-203.
- The parser has `remoteUser`, `remoteEnv`, `containerUser`, `updateRemoteUserUID`, `overrideCommand`, `workspaceMount`, `workspaceFolder`, `dockerComposeFile`, `runServices` and all six lifecycle commands. [src] `devcontainer_json.rs` lines 269-306.
- For Compose, `overrideCommand` defaults to `false`. [src] `devcontainer_json.rs` lines 346-350 and the test at line 681.
- `build_and_run` calls `run_initialize_commands` first. It runs `initializeCommand` in the local project folder. [src] `crates/dev_container/src/devcontainer_manifest.rs` lines 2299-2302 and 2424-2440.
- A Compose service with `image` and empty `features` is only inspected. No image build runs. [src] `devcontainer_manifest.rs` lines 1205-1211.
- The runtime override for Compose adds labels, metadata and the volumes of features. It sets `entrypoint` only when `overrideCommand` is true. [src] `devcontainer_manifest.rs` lines 1356-1470 and 881-895.
- The project name follows the Dev Containers CLI. It reads `name:` from the Compose files. [src] `devcontainer_manifest.rs` line 2513 onward.
- Zed finds an existing container by the labels `devcontainer.local_folder` and `devcontainer.config_file`. [src] `devcontainer_manifest.rs` lines 126-138. The Dev Containers CLI uses the same label names. So Zed can find the container that VS Code made. [inference]
- `remoteEnv` merges over the container environment. `${containerEnv:PATH}` is replaced. `HOME` is removed from the merge. [src] `devcontainer_manifest.rs` lines 208-223.
- Server install: unless `upload_binary_over_docker_exec` is set, Zed tries a download in the container with `curl`, then `wget`. On failure it downloads on the host and uploads with `docker exec`. The server goes in the home folder of the remote user. [src] `crates/remote/src/transport/docker.rs` lines 121, 302-351 and 670-734.
- Before the user allowed `zed.dev`, it returned `403` from the sandbox proxy. `raw.githubusercontent.com` returned `200`. [measured] `curl -w '%{http_code}'`.
- "The source code, language servers, tasks, and the terminal all run on the remote server." Local extensions "will be propagated to the remote server." [doc] https://zed.dev/docs/remote-development
- "The remote server will not use your local machine's proxy configuration." When proxy variables are set on the remote, "Zed will automatically use them when downloading language servers". [doc] same page.
- "Zed forwards your local user settings to the server, where server settings override them." [doc] same page.
- The live page `zed.dev/docs/dev-containers` agrees with the `v1.32.0` source page. It adds the example `docker rm -f <container>`. [doc] https://zed.dev/docs/dev-containers
- The proxy allow list has `github.com`, `*.githubusercontent.com` and `registry.npmjs.org`. [src] `.devcontainer/policy/agent.yaml`. The image has Node 24 at `/opt/mise/installs/node/24/bin/node`. [measured] `which node`.

## Effect on the sandbox

- VS Code extensions map to Zed as follows. Python (ruff and ty) and YAML are built in. TOML, Terraform and just need extensions. [doc, prior note] [vm-editor-options](vm-editor-options.md). A Zed match for `timonwong.shellcheck` is UNVERIFIED.
- The VS Code-only parts stay harmless: the tmpfs mounts `/usr/local/bin` and `/home/agent/.docker`, and `customizations.vscode`. [inference]
- Test before a switch: open the sandbox in Zed. Check that `init.sh` runs, that the containers are the same, and that YAML, Terraform and Python show diagnostics. Then compare `ps -eo rss,args` with the numbers in [agent-sandbox-memory-footprint](agent-sandbox-memory-footprint.md).

## The VS Code look and keys

Source: `docs/src/migrate/vs-code.md`, `visual-customization.md`, `key-bindings.md`, `git.md`, `windows-and-projects.md`, `assets/settings/default.json` and `assets/keymaps/` at tag `v1.32.0`. Also the page `zed.dev/extensions?query=vscode`, read on 2026-12-09.

- `base_keymap` takes `"VSCode"`. The default is `"Zed"`. [src] `assets/settings/default.json` lines 15-27.
- The migration guide lists four keys as different from VS Code. The guide table uses macOS keys. On Linux the default keymap has three of them as in VS Code: `alt-up`/`alt-down` move a line, `ctrl-\` splits, and `ctrl-r` opens a recent project. [src] `assets/keymaps/default-linux.json` lines 545-546, 598 and 651. [doc] `migrate/vs-code.md`. I did not find `shift-alt-right` (expand selection) in that file. [src]
- "Zed doesn't import extensions or keybindings". The action `zed::ImportVsCodeSettings` imports about 100 editor, terminal, tab, panel and git settings. [doc] `migrate/vs-code.md`.
- Default docks: project panel, git panel and outline panel `right`. Agent panel and threads sidebar `left`. Terminal and debugger `bottom`. [src] `default.json` lines 892, 1020, 1098, 1187, 1201, 2105 and 3039.
- The panel buttons are in the status bar. Each panel has `"button"` to show or hide its status bar icon. [doc] `visual-customization.md` lines 127-136. `default.json` has no activity bar setting. [src] `rg -i activity` found none. So Zed has no VS Code activity bar. [inference]
- Panel Layout > Classic (`workspace::UseClassicLayout`) restores the editor layout. Agentic keeps the threads sidebar and the agent panel on the left. [doc] `windows-and-projects.md` line 10.
- `disable_ai` turns off all AI features. `telemetry.metrics` and `telemetry.diagnostics` default to `true`. `title_bar.show_menus` defaults to `false`. [src] `default.json` lines 1734-1746 and 640.
- The worktree picker is in the title bar, next to the project picker. It creates, switches and opens worktrees. [doc] `git.md` lines 200-212.
- Extensions on zed.dev: `vscode-dark-modern` (307k downloads), `vscode-dark-plus`, `vscode-light-modern`, and the icon themes `vscode-icons` and `vscode-great-icons`. The search showed no shellcheck extension. [doc] `zed.dev/extensions?query=vscode`.
- `api.zed.dev` returns `403` from the proxy. [measured]
- `git.md` says "By default, the Git Panel docks on the left." `default.json` sets `git_panel.dock` to `"right"`. The two sources disagree. [doc] `git.md` line 41. [src] `default.json` line 1098.
- The Git Panel shows the active repository and branch, the changed files and the staging state. It has a flat list (default) and a tree view. [doc] `git.md` lines 27-49.
- `git.worktree_directory` defaults to `"../worktrees"`. When the folder is outside the project root, Zed appends the project name. So `"../engineersdaybook.worktrees"` gives `~/engineersdaybook.worktrees/engineersdaybook/<name>`, not the AGENTS.md path. [doc] `reference/all-settings.md` lines 7327-7351. [inference] for the example path.
- Zed creates a new worktree in detached HEAD. You pick the branch after the switch. [doc] `git.md` lines 214-216.
- On 2026-12-09, `ZedCustomization` on the `main` branch still has only `extensions`. [src] `crates/dev_container/src/devcontainer_json.rs` lines 200-203 on `main`.
- A project file `.zed/settings.json` overrides user settings for that project. "Settings that affect the editor globally (like `theme` or `vim_mode`) only work in user settings." [doc] `configuring-zed.md` lines 43-60.
- Git settings "are not read from project `.zed/settings.json` files". Put them in user or server settings. [doc] `reference/all-settings.md` lines 3491-3496.
- When a project is trusted, Zed syncs project settings and downloads and starts language and MCP servers. [doc] `reference/all-settings.md` line 2268.

## Remote Docker host (added later on 2026-12-09)

- `DevContainerContext::from_workspace` takes the local `fs` of the app and the local project environment. [src] `crates/dev_container/src/lib.rs` lines 108-124.
- The "Open in Container" prompt returns early when the worktree is not local. [src] `crates/recent_projects/src/dev_container_suggest.rs` line 99.
- Issue #59500 "Support connecting to remote devcontainers (devcontainer on remote host)" is open, with 173 reactions. [src] https://github.com/zed-industries/zed/issues/59500
- PR #62680 added a `DockerHost::Ssh` option. It closed on 2026-10-22 with no merge. PR #65198 combined it with other changes. It closed on 2026-10-05 with no merge. [src] https://github.com/zed-industries/zed/pull/62680 and https://github.com/zed-industries/zed/pull/65198
- A container that already runs skips `initializeCommand`. Zed runs it only when it must start the container. [src] `crates/dev_container/src/devcontainer_manifest.rs` lines 2441-2452.

## Settings for the VS Code experience (added later on 2026-12-09)

- The HTTP client uses `rustls-platform-verifier`. It falls back to the bundled webpki roots only when the platform verifier fails to load. [src] `crates/http_client_tls/src/http_client_tls.rs` lines 3-24. On Linux the platform verifier reads the system CA file, which `compose.yaml` replaces with the proxy CA. [inference]
- The remote server builds its HTTP client from `read_proxy_settings`, and `http_client::read_proxy_from_env` reads the proxy variables. [src] `crates/remote_server/src/server.rs` lines 24, 810-816 and 1434.
- Zed uses `node` and `npm` from `PATH` when the version is 22 or later. Else it downloads Node `v24.22.1`. `node.path` and `node.npm_path` override the lookup. [src] `crates/node_runtime/src/node_runtime.rs` lines 114-195, 609 and 910. [src] `default.json` lines 2386-2399. The image has Node 24 under `/opt/mise/installs/node/24/bin/`. [measured]
- `suggest_extensions` (default `true`) suggests extensions for the files you open. `auto_update_extensions` pins one extension with `false`. By default each extension updates when Zed starts. [src] `default.json` line 2408. [doc] `reference/all-settings.md` lines 392-407.
- `toolbar.breadcrumbs` defaults to `true`. `show_whitespaces` defaults to `"selection"`. `minimap.show` defaults to `"never"`. [src] `default.json` lines 583, 599 and 697-706.
- The only task hook is `create_worktree`. It runs after Zed creates a linked worktree. Hook tasks come from global and worktree-local `tasks.json`. [doc] `tasks.md` lines 233-241.
- Theme names: the extension `vscode-dark-modern` 0.1.6 has the theme `VSCode Dark Modern`. The extension `vscode-icons` 13.0.0 has the icon theme `VSCode Icons for Zed (Dark)` and seven others. [src] `zed-industries/extensions` `extensions.toml` and `.gitmodules`, `kevcamel/vscode_dark_modern.zed` `themes/vscode-dark-modern.json`, `vscode-icons/vscode-icons-zed` `icon_themes/vsicons-icon-theme-zed.json`.
- Extension IDs on zed.dev: `toml`, `terraform`, `just` and `basher` (bash-language-server). No extension names shellcheck. [doc] `zed.dev/extensions` searches for toml, terraform, just and bash.

## Omazed (added later on 2026-12-09)

Source: `APS6/omazed` `v2.2.0` (released 2026-09-21): `README.md`, `omazed`, `omazed-font.sh` and `omazed-theme.tpl`.

- Omazed writes `~/.config/zed/themes/omazed.json` from the Omarchy palette. The theme name is `Omazed`. [doc] `README.md`. [src] `omazed-theme.tpl` lines 3 and 7.
- Omazed sets `"theme": "Omazed"` in `settings.json` once, after install or update. It writes a temp file with `awk` and replaces `settings.json` with `mv`. [src] `omazed` lines 313-358. So a symlink at `settings.json` becomes a plain file. [inference]
- On each Omarchy font change, Omazed sets `buffer_font_family`. It removes trailing commas with `perl`, edits with `jq`, and writes back with `cat >`. [src] `omazed-font.sh` lines 53-76. `jq` rejects `//` comments, so a `settings.json` with comments stops the font sync. [inference]
- With no font argument, Omazed takes the font from `fc-match monospace`. [src] `omazed-font.sh` lines 31-32.
- Omazed is not in the Zed extension registry. Omarchy 3.8.0 and later installs it with Zed. [doc] `README.md`. [src] `zed-industries/extensions` `extensions.toml` has no `omazed` entry.
- `terminal.font_family` defaults to the buffer font family. [src] `default.json` lines 2254-2256.

## Where each Zed setting takes effect (added on 2026-12-10)

Question: In a dev container session, which keys of `.devcontainer/configs/zed-settings.json` must be in the host user settings? The owner saw that `disable_ai` works only in the host user settings.
Source: `crates/settings_content/src/{settings_content,project,editor,language}.rs`, `crates/project/src/project.rs`, `crates/title_bar/src/title_bar.rs`, `crates/edit_prediction_ui/src/edit_prediction_button.rs` and `crates/zed/src/zed.rs` at tag `v1.32.0`. `crates/settings/src/settings_store.rs`, `crates/project/src/project_settings.rs` and `crates/remote_server/src/server.rs` at tags `v1.32.0` and `v1.30.2`. A GitHub code search for `set_server_settings` on `main`.

- A project `.zed/settings.json` can set only the fields of `ProjectSettingsContent`: the language settings, the worktree settings, `lsp`, the project `terminal`, `dap`, `context_servers`, `load_direnv`, `git_hosting_providers` and `disable_ai`. [src] `project.rs` lines 44-87.
- All other keys are fields of `SettingsContent` outside `project`: `theme`, `base_keymap`, `title_bar`, `project_panel`, `git_panel`, `outline_panel`, `collaboration_panel`, `telemetry`, `suggest_extensions` and the editor `toolbar`. [src] `settings_content.rs` lines 174-330, `editor.rs` line 70. So they work only in user settings. [inference]
- `show_whitespaces` is a language setting. A project file can set it. [src] `language.rs` line 722.
- `disable_ai` is a `SaturatingBool`. A merge can set it to `true`, but never back to `false`. [src] `settings_content.rs` lines 1648-1671.
- Per-file checks read `disable_ai` from the project settings of the file worktree. [src] `project.rs` lines 1234-1249. The title bar, the edit prediction button and the agent setup in `zed.rs` read `DisableAiSettings::get_global` or `get(None)`. [src] `title_bar.rs` lines 199 and 1305, `edit_prediction_button.rs` lines 75 and 1808, `zed.rs` lines 828-837, 2153-2159 and 2416.
- The global value is a merge in this order: defaults, `global_settings.json`, user settings, server settings. Then `recompute_values` merges the `disable_ai` of each project settings file into the global value with OR. [src] `settings_store.rs` lines 1380-1411 at `v1.32.0`, line 1410 at `v1.30.2`. So a project `.zed/settings.json` with `disable_ai: true` also hides the global AI UI. [inference]
- The client applies a project settings file only after the user trusts the worktree. Until then, the file waits in `pending_local_settings`. [src] `project_settings.rs` lines 1449-1470.
- Only the remote server calls `set_server_settings`. [src] code search: `remote_server/src/server.rs`, its tests and `settings_store.rs`. The client sends its user settings to the server with `UpdateUserSettings`. [src] `project_settings.rs` lines 1067-1090. No message sends the server settings back to the client. [inference] So the container `~/.config/zed/settings.json` never reaches the window, and `disable_ai` there does not hide the AI UI. [inference]
- The UI runs on the host. The server settings in the container override the forwarded user settings on the server only. [doc] `zed.dev/docs/remote-development`.
- On 2026-12-10, the owner runs Zed `1.30.2` on the host. The container has `zed-remote-server-stable-1.30.2` and no `~/.config/zed/settings.json`. The host `settings.json` has `theme`, `buffer_font_family`, `telemetry` and `disable_ai`, but no other key of `configs/zed-settings.json`. [measured] `zed --version`, `docker exec`, `jq`.
- Later on 2026-12-10, the owner merged the keys into the host settings and removed `configs/zed-settings.json` from the repo.
