# Sandbox image

Guidance for agents working on `.devcontainer/agent/`.

## Tool/completion coupling

When adding or removing tools in `agent/tools/*.toml`, update the `[hooks] postinstall` of the same file. Add one completion line for each tool that has a bash completion. Remove the line of each tool that you remove. Completions are written to `~/.local/share/bash-completion/completions` at image build time. The `.bashrc` sets `BASH_COMPLETION_USER_DIR` so bash reads them.

Tools differ in how they print completions. Check `<tool> --help` for the syntax. Examples:
- Most tools: `<tool> completion bash`
- Some tools: `<tool> --completions bash` (e.g., `just`)
- Others: `<tool> generate-shell-completion bash` (e.g., `uv`)

## Shell init cache

`agent/shell-cache.sh` runs at image build time. It runs mise, starship, fzf and bash-completion once, and writes plain files to the home skeleton. `agent/.bashrc` sources them from `/usr/share/sandbox/home/.cache/shell-init`. Under gVisor a large program takes 0.1 to 1 s to start, so a command substitution in `.bashrc` is slow. Do not add one.

- To add a shell tool with an init script, write its output in `shell-cache.sh` and add a `source` line to `.bashrc`.
- The script flattens the completion part of `fzf --bash` and the bash-completion framework into static definitions. It fails the build if a fresh shell with the flat files differs from the original scripts.
- The Dockerfile removes `/etc/profile.d/bash_completion.sh`. Otherwise each login shell loads the framework a second time.
- The cache is in the image, not in the home volume. A new image brings a new cache.

## LSP server coupling

When adding a language server to `agent/tools/lsp.toml`, also add it to `configs/fresh-config.json`:

1. Add an entry to `lsp.<language>`: `{"command": "<tool>", "auto_start": true}`
2. If the tool is also a formatter, add it under `languages.<language>.formatter`

`fresh-config.json` is a copy of `~/.config/fresh/config.json` on the host. Keep it the same as the host file.

`agent/Dockerfile` installs each Fresh package with one `ADD` line at a pinned commit. When you add a package, copy a line and change the repo, the commit, the subfolder after the colon and the target folder.

## Claude Code plugin coupling

A plugin change edits three files in one commit:

1. `agent/Dockerfile`: the `claude plugin marketplace add` and `claude plugin install` lines.
2. `configs/managed-settings.json`: the entries in `enabledPlugins`, `extraKnownMarketplaces`, `appendPlugins` and `strictKnownMarketplaces`.
3. `README.md`: the row in the table "Claude Code plugins" and the row in the table of pinned versions.

Pin a GitHub plugin to the full commit SHA of its release tag. Use the same SHA in the Dockerfile, in `extraKnownMarketplaces` and in `strictKnownMarketplaces`: `claude plugin marketplace add` refuses a source that differs from the managed entry. Write the tag and the SHA in the README row.

Install a GitHub plugin into the seed `/opt/claude-seed` with `CLAUDE_CODE_PLUGIN_CACHE_DIR`, and list it in `appendPlugins`: `allowManagedHooksOnly` blocks a seeded plugin that no list names. Keep a local plugin in a folder of root under `/opt`. The agent then cannot change the plugin.

`lifecycle/on-create.sh` removes `~/.claude/plugins` at each container create. The image is the only place that installs a plugin.

## VS Code extension coupling

`devcontainer.json` is the one list of the VS Code extensions: `customizations.vscode.extensions`. To add or remove an extension, edit that list. VS Code installs them at first attach through the proxy, which allowlists the Marketplace hosts. No image rebuild is needed.

## Fresh theme

`fresh-config.json` sets `"theme": "omarchy-terminal.json"`. Keep this value, and keep the same value in `~/.config/fresh/config.json` on the host. The theme extends the built-in `terminal` theme. It takes its colors from the ANSI palette of the terminal, so it follows each Omarchy theme on the host and in the sandbox.
