# TTT 2.0 for worktree review in the devcontainer sandbox

Question: How do we set up TTT in the `.devcontainer/` sandbox to review an agent worktree, with Python and Bash support?

Source: the release notes, the source and the docs of `eugenioenko/ttt` at tag `v2.0.0` (commit `4a4913fc58e85be304dc510e24e28e96231cd525`, released 2026-12-10), and the plugins of `eugenioenko/ttt-plugins` at commit `ca7d59bb1f6dc9d706fcefc5167765837c31412b`. Read on 2026-12-20. We ran nothing: the sandbox did not allow a run of the downloaded binary.

Evidence tags: **source** means the code says it, and the path follows. **documented** means the docs say it. **inferred** means we drew the conclusion and no source states it.

## Findings

1. **Version.** `v2.0.0` adds a debugger (DAP). The release notes say it is not a breaking release. Some defaults changed: `Ctrl+L F` runs the external formatter, `Ctrl+L E` the LSP formatter. **documented** (release notes `v2.0.0`).
2. **Assets.** The release has a raw binary per platform, for example `ttt-linux-amd64`. **source** (release assets).
3. **No shell completion.** The CLI parses its flags by hand and has no completion command. **source** (`cmd/ttt/main.go`).
4. **One server per language.** "A language uses one server, so checking an alternative such as `ruff` replaces `pyright`." **documented** (`docs-web/src/content/docs/guides/lsp.md`).
5. **Settings file.** TTT reads `~/.config/ttt/settings.json`. It has no environment variable for the path, only the flag `--config`. **documented** (`docs-web/src/content/docs/reference/settings.md`).
6. **External formatters.** `formatters.<ext>` gives a command that reads stdin and writes stdout. With `editor.formatOnSave`, an external formatter wins over the LSP formatter. **documented** (`reference/settings.md`, section Formatters).
7. **Python and Bash plugins only write settings.** `lsp-ruff` sets `lsp.servers.python` to `ruff server`. `lsp-python` sets pyright. `lsp-bash` sets `bash-language-server start` for `.sh` and `.bash`. `formatter-ruff` sets `formatters.py`. `formatter-shfmt` sets `formatters.sh` and `formatters.bash`. Each plugin has only an install hook and an uninstall hook. **source** (`<plugin>/plugin.lua` in `ttt-plugins`). So the same keys in `settings.json` give the same result with no plugin install. **inferred**.
8. **Herdr plugin.** `herdr plugin install eugenioenko/ttt/herdr-plugin` installs the plugin `ttt.editor`. Its pane `editor` opens TTT in a new tab. It finds the folder in this order: `checkout_path` of the active worktree, `focused_pane_cwd`, `workspace_cwd`, `.`. It needs Herdr `0.8.2` or later. **source** (`herdr-plugin/herdr-plugin.toml`, `herdr-plugin/scripts/open-worktree.sh`).
9. **The Herdr plugin build can download TTT.** Its build step `scripts/install.sh` does nothing when `ttt` is on `PATH`. Otherwise it pipes `install.sh` from the branch `main` into `sh`. **source** (`herdr-plugin/scripts/install.sh`).
10. **Key.** The README of the Herdr plugin suggests `prefix+e`. Herdr `0.9` binds `prefix+e` to `edit_scrollback` by default. `prefix+t` has no default binding. **source** (`herdr --default-config`).
11. **Workspace plugins and launch files.** TTT loads plugins from `<workspace-root>/plugins/<plugin-name>/`. A new plugin, or a plugin with new permissions, shows an approval dialog before it loads. Approvals are in `~/.config/ttt/plugins.ttt.json`. **documented** (`guides/plugins.md`, `guides/plugin-authoring.md`). The debugger reads its targets from `.ttt/launch.json`, then `.vscode/launch.json`. **documented** (`reference/settings.md`).
12. **Markdown preview is built in.** TTT `v2.0.0` has the command **Toggle Markdown Preview** and a tab bar button **Show Markdown preview**. The plugin `markdown-preview` only opens the same Markdown widget in a tab. **source** (`internal/ui/editor_group_markdown.go`, `internal/i18n/en.json`, `markdown-preview/plugin.lua`).
13. **A grammar needs no plugin.** `editor.grammars` loads a `.tmLanguage.json` file, with a path relative to `~/.config/ttt/`. TTT embeds no Just grammar. The plugin `lang-just` holds only `syntaxes/just.tmLanguage.json` (MIT, from `nefrob/vscode-just`) and its `grammars` entry. **documented** (`reference/settings.md`, section Grammars), **source** (`lang-just/plugin.ttt.json`, `lang-just/NOTICE`).
14. **Markdown, YAML and Terraform plugins only write settings.** `lsp-markdown` sets `marksman server`. `lsp-yaml` sets `yaml-language-server --stdio`. `lsp-terraform` sets `terraform-ls serve` for `.tf` and `.tfvars`. **source** (`<plugin>/plugin.lua`).
15. **Format on save falls back to the language server.** With no external formatter for an extension, format on save uses the LSP formatter. So a `formatters.yaml` entry keeps the formatter of yaml-language-server off the YAML files. **documented** (`reference/settings.md`, section Formatters).
16. **No Mermaid.** The Markdown preview shows a `mermaid` fence as code. Issue #1128 (closed 2026-11-04) lists Mermaid as "Not planned", because it "can't be drawn properly in a terminal". On 2026-12-20, a search for `mermaid` found no PR in `eugenioenko/ttt` and no issue or PR in `eugenioenko/ttt-plugins`. A plugin can draw an image with `panel:image` in the Kitty graphics format, but not inside tmux. **documented** (https://github.com/eugenioenko/ttt/issues/1128, `guides/plugin-authoring.md`).

## Choices for the sandbox

- Python: `ty server` as the language server, for go to definition, hover and types. `ruff format` as the formatter. `ruff server` gives no go to definition. **inferred**.
- Bash: `bash-language-server` from npm. `shfmt` as the formatter. That `bash-language-server` runs the `shellcheck` on `PATH` is from memory: its docs were not read. **inferred**.
- Install the Herdr plugin after the mise tools, with `ttt` on `PATH`, so finding 9 does not apply.
