# Mermaid sequence diagrams in the terminal

Question: How does a terminal user see the Mermaid `sequenceDiagram` blocks that Claude Code prints inside Herdr?

Source: Herdr 0.9.5, Claude Code 2.1.332, `claude-mermaid-render` v0.4.0. Research date: 2026-11-28. Checked in a live session: 2026-11-29.
Related: [mermaid-parse-check](mermaid-parse-check.md): `mmdc` needs a Chrome binary, so it cannot check the fences in the sandbox. `mermaid.parse()` in jsdom can.
Related: [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md): the settings reference agrees that a force-enabled plugin is exempt from `allowManagedHooksOnly`.

Evidence tags: **[repo]** means a check in this repo or in the agent sandbox. **[primary]** means the docs, README, source or release page of the project. **[secondary]** means a third-party report that we did not check.

## Verdict

Use the Claude Code plugin `ejklock/claude-mermaid-render` in its default `unicode` mode. It draws each closed `mermaid` fence as a box-and-arrow card. It works in any terminal and inside Herdr.

1. **Herdr shows images only in the Kitty graphics format.** It drops sixel and iTerm2 images. A `foot` terminal (sixel only) shows no image inside Herdr. Kitty and Ghostty do.
2. **The `unicode` mode needs no image protocol.** It runs inside the Claude Code process. It needs no extra package.
3. **The `image` mode is optional.** It needs kitty or Ghostty on the host, `librsvg2-bin` in the sandbox and `CLAUDE_CODE_FORCE_TERMINAL_IMAGES=1`.
4. **No primary source gives memory figures for terminals.** Measure with `ps -o rss` on the host if memory decides the choice.

## Options

"Works in Herdr" means that the project says so or that its image format is Kitty graphics. We tested only the first row in this setup.

| Tool | `sequenceDiagram` | Output | Needs Kitty graphics? | Works in Herdr? | Maintenance | Source |
|---|---|---|---|---|---|---|
| claude-mermaid-render (Claude Code plugin) | Yes | Unicode card, or PNG in `image` mode | `image` mode only | Yes, the README shows Herdr in Ghostty | v0.4.0, 2026-11-02 | https://github.com/ejklock/claude-mermaid-render |
| claude-plugin-mermaid (Claude Code plugin) | Yes | Unicode in the terminal | No | Yes (text) | Updated 2026-10-22 | https://github.com/WhiteKr/claude-plugin-mermaid |
| herdr-visuals (Herdr plugin) | Yes | PNG in a side pane | Yes | Yes, Herdr 0.9.2+ | v0.2.0, 2026-10-05 | https://github.com/hx-w/herdr-visuals |
| herdr-plugin-mermaid-preview (Herdr plugin) | Yes | PNG in a plugin tab | Yes | Yes | Last commit 2026-11-24 | https://github.com/Volpestyle/herdr-plugin-mermaid-preview |
| herdr-mermaid-lite (Herdr plugin) | Yes | PNG in a side pane | Yes | Yes | Last commit 2026-11-20 | https://github.com/LosEcher/herdr-mermaid-lite |
| maidog (CLI and Herdr plugin) | Yes | Unicode | No | Yes | v0.1.0, 2026-10-10 | https://github.com/dynaum/maidog |
| mermaid-ascii (Go CLI) | Yes | ASCII or Unicode | No | Yes | 1.6.2, 2026-11-17 | https://github.com/AlexanderGrooff/mermaid-ascii |
| mermaid-cli `mmdc` | Yes | SVG, PNG or PDF file | The viewer needs it | Through a Kitty viewer | 12.2.0, 2026-11-02 | https://github.com/mermaid-js/mermaid-cli |

## Findings

| Claim | Source |
|---|---|
| Herdr passes only Kitty graphics. Sixel from `foot` does not show in a pane. The Herdr team closed the issue as not planned. | [primary] https://github.com/herdrdev/herdr/issues/4330 |
| The Herdr 0.9.5 binary has 0 `sixel` and `1337;File` strings. It has 307 `kitty` strings. | [repo] `strings` on `/opt/mise/installs/herdr/0.9/herdr` |
| `terminal.kitty_graphics` defaults to `true`. It draws pane images on a Kitty-compatible outer terminal. | [primary] https://github.com/herdrdev/herdr/blob/master/docs/next/website/src/content/docs/configuration.mdx |
| The plugin v0.4.0 needs Claude Code 2.1.292+. The sandbox has 2.1.332. | [primary] plugin README. [repo] `claude --version` |
| The `unicode` mode draws with the bundled `hooks/vendor/mermaid.js` (beautiful-mermaid). It makes no network call. We did not audit the vendor bundle. | [primary] https://github.com/ejklock/claude-mermaid-render/tree/v0.4.0/hooks |
| The `image` path of `register.tsx` starts processes (`node`, `rsvg-convert`, `mkdir`, `rm`) and writes and reads files in `$TMPDIR/mermaid-render`. The `unicode` path does not run this code. `claude plugin validate` lists these calls: `$.env.get`, `$.fs.read`, `$.fs.write`, `$.process.run`, `$.session.id` and `$.ui.resolve`. | [primary] https://github.com/ejklock/claude-mermaid-render/blob/v0.4.0/hooks/register.tsx. [repo] `claude plugin validate` |
| `allowManagedHooksOnly` is `true` in the sandbox. It did not block the plugin. The debug log shows `hooks module mermaid-render@mermaid-render loaded` with `tier prepend` and `events: ui.render`. | [repo] `claude --debug-file` run on 2026-11-29. [primary] https://code.claude.com/docs/en/plugins/mods/admin.md |
| A new interactive session in a Herdr pane drew the `sequenceDiagram` as a card. The debug log has no plugin error. | [repo] test on 2026-11-29 |
| One session kept the source text until the user ran `/reload-plugins`. After that, the card appeared. | [repo] user report on 2026-11-29 |
| Anthropic has no built-in terminal renderer for Mermaid. An output style can only tell Claude how to write diagrams. | [primary] https://code.claude.com/docs/en/output-styles.md |
| `.devcontainer/lifecycle/on-create.sh` deletes `~/.claude/plugins` at each container create. A plugin must come from the image. | [repo] `.devcontainer/lifecycle/on-create.sh` |
| The Artifact tool renders `mermaid` fences in a browser on claude.ai. The page is private by default. | [primary] Artifact tool description |

## Terminals that show an image inside Herdr

| Terminal | Image format | Image inside Herdr? | Memory figures |
|---|---|---|---|
| foot | Sixel | No | None found |
| Ghostty | Kitty graphics | Yes | None found |
| kitty | Kitty graphics | Yes | None found |
| WezTerm | Kitty (partial), sixel, iTerm2 | Not certain | None found |
| Alacritty | None | No | None found |

## Decision

1. Install the `unicode` mode in the sandbox image. PR #427 did it.
2. Switch to the `image` mode only if the host terminal becomes kitty or Ghostty. Add `librsvg2-bin` to the image first. Read `.devcontainer/AGENTS.md`.
3. Keep Mermaid as the source format. `AGENTS.md` section 9 requires a Mermaid `sequenceDiagram` for flows.

## Open questions

- We do not know the host terminal.
- We tested only the `unicode` mode of the plugin. We tested no other row of the table. The Herdr support of the `image` mode comes from the README of the plugin.
- We do not know why one session did not load the plugin until `/reload-plugins`.
- `claude plugin test` prints "hooks modules are turned off here". The plugin still loads in a real session. We did not find the reason.
- Most Herdr and Claude Code Mermaid plugins have one author and few stars. Read the code before you install one.
