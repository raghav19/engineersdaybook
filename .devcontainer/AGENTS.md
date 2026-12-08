# Sandbox image

Guidance for agents working on `.devcontainer/agent/`.

## Tool/completion coupling

When adding or removing tools in `agent/tools/*.toml`, update the `[hooks] postinstall` of the same file. Add one completion line for each tool that has a bash completion. Remove the line of each tool that you remove. Completions are written to `~/.local/share/bash-completion/completions` at image build time. The `.bashrc` sets `BASH_COMPLETION_USER_DIR` so bash reads them.

Tools differ in how they print completions. Check `<tool> --help` for the syntax. Examples:
- Most tools: `<tool> completion bash`
- Some tools: `<tool> --completions bash` (e.g., `just`)
- Others: `<tool> generate-shell-completion bash` (e.g., `uv`)
- `sk` writes its completions and its key bindings to one file, `~/.local/share/skim/bindings.bash`. The `.bashrc` sources it. The `postinstall` hook of `dev.toml` cuts the `**<Tab>` section from this file. After a `skim` update, check that the section marker `# Completion` still exists.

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

Pin a GitHub plugin to the full commit SHA of its release tag in the Dockerfile. Write the tag and the SHA in the README row.

In `extraKnownMarketplaces` and `strictKnownMarketplaces`, name the marketplace folder of the seed as a `directory` source: `/opt/claude-seed/marketplaces/<name>`. A `github` source makes Claude Code fetch the plugin again at the first start of each new container.

Install each GitHub plugin into the seed `/opt/claude-seed` with `CLAUDE_CODE_PLUGIN_CACHE_DIR`, and list it in `appendPlugins`: `allowManagedHooksOnly` blocks a seeded plugin that no list names. Keep each plugin under `/opt`. `read_only: true` in `compose.yaml` stops the agent from changing it.

`lifecycle/on-create.sh` removes `~/.claude/plugins` at each container create. The image is the only place that installs a plugin.

## VS Code extension coupling

`devcontainer.json` is the one list of the VS Code extensions: `customizations.vscode.extensions`. To add or remove an extension, edit that list. VS Code installs them at first attach through the proxy, which allowlists the Marketplace hosts. No image rebuild is needed.

## Fresh theme

`fresh-config.json` sets `"theme": "omarchy-terminal.json"`. Keep this value, and keep the same value in `~/.config/fresh/config.json` on the host. The theme extends the built-in `terminal` theme. It takes its colors from the ANSI palette of the terminal, so it follows each Omarchy theme on the host and in the sandbox.
