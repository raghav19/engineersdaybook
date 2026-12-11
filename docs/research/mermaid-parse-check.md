# A prek hook that fails on a Mermaid syntax error

Question: Which prek hook fails when a ```` ```mermaid ```` fence in a Markdown file has a syntax error? The hook must run in the agent sandbox (nono, no Chromium, `/opt/mise` read-only) and in the workflow `.github/workflows/checks.yaml`.

Source: read on 2026-12-11. The npm registry metadata of `mermaid`, `@mermaid-js/mermaid-cli`, `@mermaid-js/parser`, `@mermaid-lint/cli` and `@mermaid-lint/core`. The source of mermaid at tag `mermaid@12.3.0` (commit `2086904`) and `@mermaid-js/parser@2.0.1` (commit `21f72f0`). The source of mermaid-cli 12.2.0 (commit `a5372aa`). The README and `docs/cli.md` of jasonworden/mermaid-lint at tag `v0.53.1`. The prek docs at tag `v0.6.1`. The mise npm backend docs. A spike in the agent sandbox (Node 24.24.0, inside nono).

Evidence tags: **[primary]** means the docs, source, registry metadata or release page of the project. **[spike]** means a test in the agent sandbox on 2026-12-11. **[search]** means a GitHub search. **[repo]** means a file in this repo.

## Answer

1. **`mmdc` is not a fit.** It exits with code 1 on a parse error, but it renders each diagram in a headless Chrome. The sandbox has no Chrome, and the proxy blocks the Chrome download host.
2. **`mermaid.parse()` runs in Node with jsdom.** Without a DOM, it fails on each flowchart that has a label. With a jsdom `window`, mermaid 12.3.0 parsed all 75 fences of this repo in 0.9 s.
3. **`@mermaid-js/parser` does not parse `flowchart` or `sequenceDiagram`.** These two types still use Jison grammars in the `mermaid` package.
4. **One maintained CLI exists: `@mermaid-lint/cli`.** It uses `mermaid.parse()` in jsdom. It is young, it has one maintainer, and it gets many releases each day.
5. **Recommendation:** install `npm:@mermaid-lint/cli` 0.53.1 with mise, and run it as a `system` hook. We did not run this CLI (see "Open questions"). The fallback is a short script on `mermaid` and `jsdom`. The spike proved that approach.

## 1. mermaid-cli (`mmdc`)

| Claim | Source |
|---|---|
| The latest release is 12.2.0 (2026-11-02). `puppeteer` `^25.0.0` is a peer dependency. Node must be 22.13.0 or later. | [primary] https://registry.npmjs.org/@mermaid-js/mermaid-cli/12.2.0 |
| A `.md` input file is "treated as Markdown and all charts (e.g. ```` ```mermaid ```` or `:::mermaid`) will be extracted and generated". `-i` takes one input file. A regex finds the fences. | [primary] https://github.com/mermaid-js/mermaid-cli/blob/a5372aa93ff4effdc7fe9d91c3371f980c15346e/src/index.js |
| For each fence, `mmdc` starts the browser with `puppeteer.launch()` and renders the diagram. It writes one image file for each fence (`<output>-1.svg`, `-2.svg`). | [primary] same file, the function `run` |
| `src/cli.js` catches each error, prints it and calls `process.exit(1)`. An invalid diagram throws an error in the render step. | [primary] https://github.com/mermaid-js/mermaid-cli/blob/a5372aa93ff4effdc7fe9d91c3371f980c15346e/src/cli.js |
| The default browser option is `headless: "shell"`. `-p <file>` passes JSON to `puppeteer.launch`, for example `executablePath` for a Chrome that is already installed, or `"args": ["--no-sandbox"]` for root or a container. | [primary] `docs/already-installed-chromium.md` and `docs/linux-sandbox-issue.md` at the same commit |
| Puppeteer downloads Chrome from `https://storage.googleapis.com/chrome-for-testing-public`. `.devcontainer/policy/agent.yaml` allows only `istio-release.storage.googleapis.com` on that domain. | [primary] https://github.com/puppeteer/puppeteer/blob/main/packages/browsers/src/browser-data/chrome-headless-shell.ts . [repo] `.devcontainer/policy/agent.yaml` |

Result: `mmdc` can be a check, because it exits with code 1. But it needs a Chrome binary, it starts a browser for each file, and it writes an image for each fence. It cannot run in the sandbox without an image change or a new proxy host. We did not run `mmdc`.

## 2. `mermaid.parse()` in Node

| Claim | Source |
|---|---|
| The npm registry got `mermaid` 12.3.0 on 2026-11-03. 12.4.0 (2026-11-27) and 12.4.1 (2026-12-01) are less than 2 weeks old. The package needs Node 22.12.0 or later. Its only export is ESM (`dist/mermaid.core.mjs`). | [primary] https://registry.npmjs.org/mermaid |
| `sanitizeText` in `diagrams/common/common.ts` calls `DOMPurify.addHook` and `DOMPurify.sanitize`. The flowchart database calls `sanitizeText` for each node label, edge label and tooltip. | [primary] https://github.com/mermaid-js/mermaid/blob/2086904e76c692331e34a45d7cc3bc30860d040e/packages/mermaid/src/diagrams/common/common.ts and `diagrams/flowchart/flowDb.ts` |
| Without a DOM, `flowchart LR\n A --> B` parses, but `A[Start] --> B` throws `DOMPurify.addHook is not a function`. A valid `sequenceDiagram` parses. A broken `sequenceDiagram` throws `Parse error on line 2`. | [spike] `mermaid@12.3.0`, plain `node` |
| The bug is open upstream as issue #6531. PR #8962 ("avoid DOMPurify.addHook crash when parsing in Node.js") is open. | [primary] https://github.com/mermaid-js/mermaid/issues/6531 |
| With `globalThis.window = new JSDOM('').window` before `await import('mermaid')`, valid flowcharts (labels, `subgraph`, `-->|yes|`) and sequence diagrams (`autonumber`, `actor`, `Note`, `loop`, `alt`) parse. Broken ones throw `Parse error on line N`. An unknown first word throws `UnknownDiagramError`. | [spike] `mermaid@12.3.0`, `jsdom@31.2.0` |
| A 15-line spike script read the 20 Markdown files of this repo with ```` ```mermaid ```` fences (46 `sequenceDiagram`, 29 `flowchart`, 4 `graph`). All 75 fences parsed in 0.86 s. A file with one broken flowchart gave exit code 1. | [spike] in nono, Node 24.24.0 |

## 3. `@mermaid-js/parser`

| Claim | Source |
|---|---|
| Version 2.0.1 (2026-10-02) exports these grammars: `architecture`, `common`, `cynefin`, `eventmodeling`, `gitGraph`, `info`, `packet`, `pie`, `radar`, the four `railroad` variants, `treeView`, `treemap` and `wardley`. It has no flowchart and no sequence grammar. | [primary] https://github.com/mermaid-js/mermaid/blob/21f72f07ea22c0af48a3149c550654e80d8e40cb/packages/parser/src/language/index.ts |
| In mermaid 12.3.0, flowchart uses `diagrams/flowchart/parser/flow.jison` and sequence uses `diagrams/sequence/parser/sequenceDiagram.jison`. | [primary] the same folders at commit `2086904` |
| Issue #5742 "@mermaid-js/parser does not parse flowchart" is open. | [primary] https://github.com/mermaid-js/mermaid/issues/5742 |

## 4. Existing hooks and CLIs

| Project | Last release | How it parses | Notes |
|---|---|---|---|
| [jasonworden/mermaid-lint](https://github.com/jasonworden/mermaid-lint) (`@mermaid-lint/cli`, MIT, 14 stars) | v0.73.1 on npm, 2026-12-11. 76 versions since 2026-06. | `@mermaid-lint/core` depends on `mermaid`, `jsdom` and `dompurify`. A WASM fast path (`@mermanjs/web`, a Rust port) runs first. When it reports an error, the CLI runs `mermaid.parse()` in jsdom. | Exit codes: 0 valid, 1 invalid, 2 usage or IO error. Semantic warnings fail only with `--strict`. `.pre-commit-hooks.yaml` (`language: node`) exists in v0.73, not at v0.53.1. [primary] README and `docs/cli.md` at v0.53.1, `.pre-commit-hooks.yaml` at HEAD |
| [suwa-sh/md-mermaid-lint](https://github.com/suwa-sh/md-mermaid-lint) | No release. Last commit 2026-12-02. | `package.json` lists `mermaid`, `jsdom`, `puppeteer` and `canvas`. | The `puppeteer` dependency downloads Chrome at install. [primary] `package.json` |
| [Lightbridge-KS/mermaid-lint](https://github.com/Lightbridge-KS/mermaid-lint) | v0.1.0, 2026-11-20 | `mermaid` 12.3.0 in `happy-dom` | 0 stars, one release. [primary] `package.json` |

Other search hits have no stars or render in a browser. [search] GitHub repository search "mermaid lint markdown", and code search for `mermaid` in `.pre-commit-hooks.yaml`, on 2026-12-11.

Facts about `@mermaid-lint/cli` 0.53.1, the newest version that is older than 2 weeks:

| Claim | Source |
|---|---|
| The npm registry got 0.53.1 on 2026-08-13. The next version, 0.53.2, came on 2026-12-09. | [primary] https://registry.npmjs.org/@mermaid-lint/cli and https://github.com/jasonworden/mermaid-lint/releases/tag/v0.53.1 |
| `@mermaid-lint/core` 0.53.1 pins `mermaid` 11.16.1 and depends on `jsdom` `^26.1.0` and `@mermanjs/web` `^0.7.0`. 0.73.1 pins `mermaid` 12.4.1. | [primary] https://registry.npmjs.org/@mermaid-lint/core/0.53.1 |
| Issue #153: the fast path accepted broken `eventmodeling` and `kanban` diagrams, and mermaid.js did not run. PR #161 closed it on 2026-08-06, before 0.53.1. | [primary] https://github.com/jasonworden/mermaid-lint/issues/153 |
| A comment in `validate.ts` at v0.73.0 says that merman is "loose" on the types of the flowchart grammar. The code at v0.73.0 has guards for this. We did not check if 0.53.1 has them. | [primary] https://github.com/jasonworden/mermaid-lint/blob/3f0acca77979152a77d650f704c73f4695ee19f0/packages/core/src/validate.ts |
| With file arguments, the CLI lints those files. With no arguments, it lints the git-tracked `.md`, `.mdx`, `.markdown` and `.mmd` files. `--no-semantic` skips the semantic checks. `--quiet` prints only the failures. | [primary] https://github.com/jasonworden/mermaid-lint/blob/v0.53.1/docs/cli.md |

## 5. Recommendation

Use `@mermaid-lint/cli` 0.53.1 from mise, with a `system` hook. This follows the other hooks of `prek.toml`: the tool comes from the mise tool lists, and the hook needs no network at run time.

The tool, in `.devcontainer/agent/tools/dev.toml`:

```toml
# Checks the Mermaid fences in Markdown with mermaid.parse() in jsdom. Needs node from runtimes.toml.
"npm:@mermaid-lint/cli" = "0.53.1"
```

The hook, in `prek.toml`:

```toml
# Fails when a mermaid fence in a Markdown file has a syntax error. Docs: https://github.com/jasonworden/mermaid-lint/blob/v0.53.1/docs/cli.md
[[repos.hooks]]
id = "mermaid-lint"
name = "mermaid-lint"
language = "system"
entry = "mermaid-lint --quiet --no-semantic"
types = ["markdown"]
```

The changes in `.github/workflows/checks.yaml`: copy `runtimes.toml` too, and add `node` and `npm:@mermaid-lint/cli` to `install_args`. The CLI needs Node 22 or later. The mise docs say: "Add `node` to `[tools]`: mise installs it before your npm tools, but never adds it for you." [primary] https://mise.jdx.dev/dev-tools/backends/npm.html

Do these checks before the merge:

1. Run `mermaid-lint --quiet --no-semantic` on the 20 files that have fences → check: exit code 0.
2. Break one flowchart label and one sequence arrow → check: exit code 1, with the file and the line.
3. Run `prek run --all-files mermaid-lint` in the sandbox and in CI → check: the hook passes in both places.

Risks:

- **One maintainer, fast churn.** The project made 20 releases from 2026-12-09 to 2026-12-11. Renovate will propose a new version almost each day. Only 0.53.1 is older than 2 weeks today.
- **Not the upstream parser alone.** The WASM fast path decides "valid" before `mermaid.parse()` runs. A fast-path bug can hide a syntax error (issue #153).
- **mermaid 11.16.1 in 0.53.1.** The renderers of this repo can use mermaid 12. A diagram that is valid only in 12 can fail the hook.
- **An image change.** The sandbox gets the tool only after an image rebuild. `.devcontainer/AGENTS.md` gives the steps.

Fallback, if the CLI fails a step of the check: a local script of about 15 lines, as in the spike. It sets a jsdom `window`, imports `mermaid`, extracts each fence with one regex and calls `mermaid.parse()`. It uses only the upstream parser. It is own code, and it needs `mermaid` and `jsdom` in one `node_modules` folder. One mise `npm:` tool cannot give that, because mise installs each npm tool in its own folder. A `package.json` in the repo or a prek `language = "node"` hook can give it. We did not test either.

## Open questions

- We did not run `@mermaid-lint/cli`. The auto mode classifier of the sandbox denied the install of a third-party npm package.
- We did not run `mmdc`, because the sandbox has no Chrome.
- We did not test the mise `npm:` backend in the image or in `jdx/mise-action`.
- We did not check if 0.53.1 has the flowchart guards for the fast path that v0.73.0 has.
