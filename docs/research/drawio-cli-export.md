# draw.io export from the command line

Question: Which command-line tool converts a `.drawio` file to SVG and PNG, one file for each page, with no window? Does a tool exist that does not need a browser engine or a display? For the `just diagram-export` recipe and the `drawio-export` workflow (`docs/agents/diagrams.md`).

Research date: 2026-12-10.

Evidence tags: [doc] a page that was opened. [src] a repo file that was read. [run] a command that ran in CI. [unverified] no primary source was opened.

## The draw.io desktop CLI

From the [drawio-desktop README](https://github.com/jgraph/drawio-desktop/blob/dev/README.md), section "Command line" [doc]:

- "`drawio -x` exports diagram files and folders without opening a window, and `drawio --help` lists all options."
- Example: `drawio -x -f svg --optimize-svg -o diagram.svg diagram.drawio`.
- `--optimize-svg` makes a smaller SVG that "looks the same in browsers". Office and Inkscape draw no text for its HTML labels.

From the `drawio-export` workflow runs on PR #616, draw.io 32.7.4 [run]:

- `-p 0` fails with "Invalid page index: pages are numbered from 1 (0-based before v27.0.2)".
- One call exports one page to SVG or PNG. The recipe calls the CLI once for each page and format.
- Each SVG export has a new random ID `ge-svg-<random>` in its `id` and its CSS. The same page gives a different file at each export.
- On the `ubuntu-latest` runner, the export works under `xvfb-run`. The D-Bus errors in the output do not stop the export.

## Other tools

- [rlespinasse/drawio-exporter](https://github.com/rlespinasse/drawio-exporter) (Rust, `cargo install drawio-exporter`) [src]: "provides enhanced capabilities to the export feature of drawio-desktop", with "Per-page export (except for xml format)". It calls draw.io desktop. It does not replace it.
- [rlespinasse/drawio-export](https://github.com/rlespinasse/drawio-export) (Docker image) [src]: its Dockerfile (branch `v4.x`) installs `drawio-exporter` 1.6.0 on the image `rlespinasse/drawio-desktop-headless:v1.79.0`. Usage: `docker run -it -v $(pwd):/data rlespinasse/drawio-export`. The GitHub Action `rlespinasse/drawio-export-action` uses this image.
- [jgraph/drawio-mcp, Claude Code plugin](https://github.com/jgraph/drawio-mcp/blob/main/plugins/README.md) (`/plugin install drawio@drawio`), the official plugin of the draw.io authors [src]: it has the MCP server and the skill `drawio`. The skill says that the desktop CLI "converts Mermaid to `.drawio`, applies ELK layouts (`--layout`), and exports to PNG/SVG/PDF. All three need the desktop app installed." Also: "PNG, SVG and PDF need the desktop CLI either way." Its export is `drawio -x -f png -e -b 10 -o diagram.drawio.png diagram.drawio`. `-e` (`--embed-diagram`) puts the diagram XML in the PNG, SVG or PDF, so draw.io can edit the image.
- [HKUDS/CLI-Anything, skill `cli-anything-drawio`](https://github.com/HKUDS/CLI-Anything/tree/HEAD/skills/cli-anything-drawio) (`pip install cli-anything-drawio`) [src]: the docstring of `utils/drawio_backend.py` says "invoke draw.io desktop CLI for diagram export" and "Requires: draw.io desktop app". It runs `drawio --export <file> --output <out> --format <fmt>`, with `--page-index` for one page. Without draw.io it stops with "draw.io desktop app is not installed".
- [shun/drawio-cli](https://github.com/shun/drawio-cli) [src]: a skill named `drawio-cli`. Its tool uses Playwright with `chromium.launch({ headless: true })`. The skill runs `npx --yes github:geekudo/drawio-cli`, and the GitHub API gives no repo `geekudo/drawio-cli`.
- [LukeCarrier/drawio-export-puppeteer](https://github.com/LukeCarrier/drawio-export-puppeteer) [src]: "exporting Draw.io diagrams to a range of formats using Puppeteer, designed as a drop-in replacement for the Draw.io desktop CLI". Puppeteer runs a headless Chromium. Last push 2024-06-18.

## Result

Each tool above draws the diagram with the draw.io JavaScript in a browser engine: Electron in draw.io desktop, or Chromium with Puppeteer. No tool in this search draws a `.drawio` file without a browser engine.

## Not verified

- Whether draw.io desktop 32.7.4 exports on Linux with no display, with the Electron flag `--ozone-platform=headless` and no `xvfb`. [unverified]
- How the image `rlespinasse/drawio-desktop-headless` gets a display. The GitHub API gave "Not Found" for a repo of that name. [unverified]
- Whether a renderer exists that is not a browser, such as the old Java export of mxGraph. If it exists, whether it draws HTML labels and the AWS shapes. [unverified]
