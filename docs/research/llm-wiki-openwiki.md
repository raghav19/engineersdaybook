# LLM wikis: Karpathy's LLM Wiki and OpenWiki

Question: What are Karpathy's "LLM Wiki" idea and the OpenWiki project, how do they work, and when do we use them in this repo?

Source: the "LLM Wiki" gist and the `langchain-ai/openwiki` repository (v0.9.0). Research date: 2026-11-28.

Related: [llm-wiki-gist-comments](llm-wiki-gist-comments.md): What the comments on the gist report after people ran the pattern. They agree with the choice of `rg` over embeddings at our size.

Evidence tags: **[primary]** means the claim comes from Karpathy's gist or from the OpenWiki repository. **[repo]** means the claim comes from a file in this repo. **[secondary]** means a third-party report that we did not check against a primary source. **Unverified** means no primary source supports the claim.

## Short answer

1. **Karpathy's LLM Wiki is an idea, not a tool.** It is one Markdown "idea file" in a gist. You give it to your coding agent. The agent builds and maintains a wiki of linked Markdown pages from a folder of raw sources. It has three layers (raw sources, wiki, schema file) and three operations (ingest, query, lint). It also has `index.md` and `log.md`.
2. **"OpenWiki" is `langchain-ai/openwiki`.** It is an MIT-licensed TypeScript CLI with about 18k stars. It is pre-1.0 (v0.9.0) and in active development. It writes an `openwiki/` folder of agent docs for a code repository. It also adds a managed block to the root `AGENTS.md`.
3. **OpenWiki is not an implementation of Karpathy's pattern.** The OpenWiki repository does not mention Karpathy. Its code mode describes a repository, with each fact linked to source lines. Its personal mode is close to Karpathy's ingest step.
4. **The two tools solve different problems.** Karpathy's pattern keeps knowledge from outside sources in order. OpenWiki keeps a description of a code base current. Neither tool writes rules or decisions. A human writes those.
5. **Decision for this repo:** use both, in two steps. Apply Karpathy's pattern to `docs/research/` with a guide (`docs/agents/research-wiki.md`). Trial OpenWiki in a worktree, and decide on CI after a review of its output. See "Fit for this repo".

## Three kinds of docs

| Kind | Example in this repo | Author | Tool |
|---|---|---|---|
| Rules and reasons | `AGENTS.md`, `docs/agents/*.md`, ADRs | A human | None |
| Knowledge from outside sources | `docs/research/*.md` | An agent, from primary sources | `/research` writes a note. Karpathy's pattern keeps the notes in order. |
| A map of the code | Partly `code/<project>/CONTEXT.md` | An agent, from the code | OpenWiki |

## Karpathy's LLM Wiki

### What it is

| Claim | Source |
|---|---|
| The gist has the title "LLM Wiki" (file `llm-wiki.md`). It is an "idea file" that you give to your own LLM agent. | [primary] https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f |
| The gist shows the creation date 2026-04-04 and one revision. It shows no license. | [primary] the gist page |
| The LLM builds and maintains a persistent wiki of linked Markdown files between you and your raw sources. The wiki is "a persistent, compounding artifact". It does not derive knowledge again at each query, as RAG does. | [primary] gist |
| "This document is intentionally abstract. It describes the idea, not a specific implementation." | [primary] gist |
| The gist followed an X post, "LLM Knowledge Bases". The post says the wiki grew to about 100 articles and 400K words. **Unverified**: x.com is not reachable from the sandbox. | [secondary] https://venturebeat.com/data/karpathy-shares-llm-knowledge-base-architecture-that-bypasses-rag-with-an |

### How it works

Three layers [primary, gist]:

| Layer | Content | Who writes it |
|---|---|---|
| Raw sources | Articles, papers, images, data files. They do not change. | You |
| Wiki | Summaries, entity pages, concept pages, cross-links, an overview. | The LLM |
| Schema | A file with the structure, conventions and workflows of the wiki. The gist names `CLAUDE.md` for Claude Code and `AGENTS.md` for Codex. | You and the LLM |

Three operations [primary, gist]:

- **Ingest.** You add a source and tell the LLM to process it. The LLM writes a summary and updates the related pages, the index and the log. One source can touch 10 to 15 pages.
- **Query.** The LLM searches the pages, reads them and answers with citations. You can file a good answer back into the wiki.
- **Lint.** From time to time, you ask the LLM to health-check the wiki. It finds contradictions, stale claims, orphan pages, missing cross-links and gaps.

Two navigation files [primary, gist]:

- `index.md` is a catalog of every page. The LLM updates it at each ingest and reads it first at each query.
- `log.md` is an append-only record. Each entry has the same prefix, for example `## [2026-04-02] ingest | Article Title`, so `grep` can parse it.

Tools and scale [primary, gist]:

- The gist compares the setup to a code base: Obsidian is the IDE, the LLM is the programmer, and the wiki is the code.
- The wiki is a git repository of Markdown files.
- The pattern "works surprisingly well at moderate scale (~100 sources, ~hundreds of pages)". It needs no embedding-based RAG.
- For a larger wiki, the gist suggests `qmd`, a local search engine for Markdown files.

Use cases in the gist: personal goals, research over weeks or months, and reading a book. A team wiki can take Slack threads and meeting transcripts.

### Workflow

```
you:  add a source to raw/, then say "ingest it"
LLM:  read the source, write a summary page, update 10-15 pages, index.md and log.md
you:  ask a question
LLM:  read index.md, then the pages, then answer with citations
you:  say "lint the wiki" from time to time
LLM:  report contradictions, orphans and gaps, then fix them
```

The pattern has no package, no install step and no CI [primary, gist].

### Difference from the `/research` skill

The repo vendors `/research` from `mattpocock/skills` [repo, `skills-lock.json`]. It is 13 lines. It starts a background agent, reads primary sources and writes one note [repo, `.claude/skills/research/SKILL.md`].

| | `/research` | Karpathy's pattern |
|---|---|---|
| Unit of work | One question gives one new note | One new source updates many pages |
| After the note exists | The note stays as written | The agent keeps it current and linked |
| Contradictions between notes | Nobody checks | The lint operation checks |
| Finding earlier work | You search the folder | The index lists each note |

The two work together. `/research` gets facts from primary sources. Karpathy's pattern keeps the notes consistent.

## OpenWiki

### Candidates

A GitHub search for `openwiki in:name` found 151 repositories. These are the relevant ones (GitHub metadata, 2026-11-28):

| Repository | Stars | Purpose |
|---|---|---|
| `langchain-ai/openwiki` | 18,157 | CLI that writes and maintains agent docs for a code base. **Best match.** |
| `kdsz001/OpenWiki` | 641 | Mac desktop app for personal knowledge. Not for code. |
| `vercel-labs/openwiki` | 147 | Hosted app that makes a source-cited wiki for any public GitHub repository. |
| `jatinmayekar/openwiki-for-claude-code` | 20 | Port of the LangChain format to a Claude Code skill. |
| `SoulKyu/openwiki-cc` | 14 | Claude Code plugin port. Archived. |
| Other small repositories | 2 to 10 | More ports and small personal-wiki tools. |

This note covers `langchain-ai/openwiki`.

### What it is

| Claim | Source |
|---|---|
| "OpenWiki is a CLI that writes and maintains agent documentation for your codebase." | [primary] https://github.com/langchain-ai/openwiki |
| It turns a code base into a linked Markdown wiki that you own. Coding agents use the wiki for context. | [primary] [README](https://github.com/langchain-ai/openwiki/blob/main/README.md) |
| It uses LangChain Deep Agents (`deepagentsjs`) as its base. The license is MIT. | [primary] README, LICENSE |
| The repository does not mention Karpathy or "LLM Wiki". A code search for `karpathy` in the repository returned 0 results. | [primary] GitHub code search |

Relation to Karpathy's pattern: both use Markdown pages, `index.md`, `log.md`, agent-maintained content and an `AGENTS.md` hook. The source differs. Code mode documents the repository itself and ties each fact to source lines. That is DeepWiki-style generation. Personal mode ingests outside sources (Notion, Gmail, web search) into `~/.openwiki/wiki`. That is close to Karpathy's ingest step [primary, README].

### How it works

- **Output.** Code mode writes `openwiki/` in the repository. It holds `quickstart.md`, `index.md`, topic folders, `.claims/`, `.page-manifest.json` and `.last-update.json`.
- **`AGENTS.md` block.** Each code run maintains an `AGENTS.md` at the repository root. OpenWiki rewrites only its own `<!-- OPENWIKI:START -->` to `<!-- OPENWIKI:END -->` block. The README documents no way to turn the block off.
- **What the block tells agents.** The wiki is optional, just-in-time context. Agents call `openwiki_search` and `openwiki_read`. They treat source code and tests as authoritative. They do not hand-edit generated pages.
- **Grounded Claims.** Each fact points to versioned evidence, for example `repo://src/server.ts#L40-L82`. When the evidence changes, OpenWiki marks the fact for confirmation, revision or removal. A clean update does no model work. Grounded Claims apply to repository code wikis only.
- **Durable page queue.** Each page is a separate job. An interrupted run resumes from `openwiki/.run.json`.
- **Brief.** `openwiki/INSTRUCTIONS.md` is a file that you write. It sets scope and priorities. OpenWiki does not rewrite it in normal runs. The README gives no style controls.
- **Scope.** `.openwikiignore` uses gitignore syntax. Ignored paths are not read.
- **Monorepos.** The README documents no subfolder mode. It documents `openwiki link`, which groups separate repositories that keep their own wikis.

### Setup

Requirement: Node.js 22.22.0 or newer [primary, README].

Path A: inside your coding agent. The agent's own model session does the work. You configure no provider.

```sh
npm install -g openwiki
openwiki integrations install claude      # or codex, cursor, opencode, copilot
# restart the agent, then ask:
# "Initialize this repository's OpenWiki from the current source and tests."
```

- Integrations install at user level by default. `--project [path]` scopes one to a repository.
- Remove one with `openwiki integrations uninstall claude`.
- Agent-driven runs support code wikis only.
- The README does not list the files that the Claude Code integration writes. **Unverified.**

Path B: the standalone CLI with its own agent.

```sh
openwiki --init       # pick a provider, credentials and model
openwiki --update     # update from changes since the last successful run
openwiki visualize    # local graph and reader on 127.0.0.1:4321
```

### Triggers

| Trigger | How | Source |
|---|---|---|
| Manual, in the agent | Ask: "Update this repository's OpenWiki for changes since its last successful run." | [primary] README |
| Manual, CLI | `openwiki --update` | [primary] README |
| Scheduled CI | GitHub Actions example: a daily cron plus `workflow_dispatch`. It runs `openwiki code --update --print` and opens a PR on branch `openwiki/update` with `peter-evans/create-pull-request`. | [primary] [`examples/openwiki-update.yml`](https://github.com/langchain-ai/openwiki/blob/main/examples/openwiki-update.yml) |
| Scheduled CI with auto-merge | A second setup. It needs a fine-grained token `OPENWIKI_PR_TOKEN`. | [primary] README |
| GitLab, Bitbucket | Example pipelines are in `examples/`. | [primary] README |
| Git hook, webhook | Not offered. | [primary] README |

The CI job needs `fetch-depth: 0`. A shallow clone hides the last documented commit [primary, example workflow].

### Requirements and providers

- Path A uses the model of the host agent, for example Claude Code with Anthropic.
- Path B supports fifteen providers. The list includes Anthropic, Gemini, Bedrock, OpenRouter and any OpenAI-compatible endpoint, such as Ollama. Keys go to `~/.openwiki/.env` [primary, README].
- The CI example uses OpenRouter and an `OPENROUTER_API_KEY` secret [primary, example workflow].
- The cost of an init or an update: **unverified**. The README gives no numbers.

### Data that leaves the machine

- **The model provider gets repository content.** This is the host agent's provider (path A) or the provider that you choose (path B). A local endpoint keeps the content local.
- **LangSmith tracing is on in the CI example.** Traces of agent runs can hold prompts and tool output. That they hold file contents is our inference. **Unverified.** Remove the tracing lines if you do not want this.
- **Telemetry is on by default.** OpenWiki sends one `openwiki_run` event to PostHog. The README says it never sends file contents, repository names, prompts or credentials. Opt out with `OPENWIKI_TELEMETRY_DISABLED=1` or `DO_NOT_TRACK=1`.
- **The visualizer loads libraries from a public CDN.**
- **Personal-mode connectors** call Notion, Gmail, Slack, X, Tavily and Hacker News.

### Maturity

| Item | Value |
|---|---|
| Created | 2026-06-22 |
| Latest release | v0.9.0, 2026-11-05. 32 releases. Pre-1.0. |
| Last commit | 2026-11-27 |
| Stars, forks | 18,163 and 1,335 |
| Open issues and PRs | 253 (the GitHub count includes PRs) |
| Dogfooding | The repository keeps its own `openwiki/` wiki and a managed `AGENTS.md`. |

## Comparison

| | Karpathy's LLM Wiki | `langchain-ai/openwiki` |
|---|---|---|
| Form | One idea file | npm CLI, MCP tools, agent integrations |
| Input | Outside sources in `raw/` | Code, tests and git history (code mode) |
| Output | `wiki/` pages, `index.md`, `log.md` | `openwiki/` pages, `.claims/`, a block in `AGENTS.md` |
| Schema | `AGENTS.md` or `CLAUDE.md` | `openwiki/INSTRUCTIONS.md` |
| Freshness | You run ingest and lint | Claims tied to source lines, plus scheduled CI |
| Outside services | Your agent's model only | Model provider, PostHog, optional LangSmith, CDN |
| License | None shown on the gist | MIT |

## When to use, when not to

Use Karpathy's pattern when:

- You collect outside material over weeks.
- You want answers that combine many sources, with citations, and you want them kept.
- The corpus is moderate (about 100 sources), so `index.md` and `grep` are enough.

Do not use it when:

- The source of truth is code. The wiki then repeats the code and drifts from it.
- The corpus is large. Add search such as `qmd`, or use another tool.

Use OpenWiki when:

- A code base is large or unfamiliar, and agents spend many turns to find where things are.
- You want descriptive docs (architecture, data flow, configuration) tied to source lines, with drift detection.
- You accept review through a docs PR and the cost of the model.

Do not use OpenWiki when:

- The docs are rules, policy or rationale (ADRs, conventions, "why" decisions). These are not in the code.
- Repository content must not go to an outside model, and you cannot run a local model.
- The repository is small. An agent reads the code faster than it reads a wiki about the code.
- You need a stable tool. OpenWiki is pre-1.0.

## Fit for this repo

What we have [repo]:

- `AGENTS.md` with hand-written rules. It points to `docs/agents/*.md`.
- `code/<project>/CONTEXT.md` and `docs/adr/` for each independent project.
- 26 research notes in `docs/research/` with primary-source citations.
- Rules for all text: ASD-STE100, `/writing-for-agents` for agent docs, PR-only changes to `main`.

Karpathy's pattern here:

- `docs/research/` already looks like the wiki layer: one note for each topic, with citations.
- It lacks the index, the log and a check across notes.
- Decision: add `docs/research/index.md`, `docs/research/log.md` and a guide `docs/agents/research-wiki.md` with the operations ingest and lint. `AGENTS.md` points to it. A skill does not fit: `docs/agents/skills.md` says `.claude/skills/` holds upstream copies only. The notes keep PR review and STE rules. The agent does not write them without review.
- This needs no new tool and no new egress.

OpenWiki here:

- **Overlap with `AGENTS.md`.** OpenWiki adds a block to the root `AGENTS.md` at each run. That block does not follow STE.
- **Wrong unit.** Code mode makes one wiki at the repository root. Our projects are independent. Subfolder support is **unverified**.
- **Weak match for content.** Most of this repo is YAML, Compose files and shell. The OpenWiki examples are TypeScript code bases.
- **Good match with PR review.** The scheduled job opens a PR and never pushes to `main`.
- **Sandbox.** Node v24 is present. `registry.npmjs.org` and `api.anthropic.com` are in `.devcontainer/policy/agent.yaml`. PostHog is not, so set `OPENWIKI_TELEMETRY_DISABLED=1`.
- Decision: run a trial in a worktree first. Use `openwiki/INSTRUCTIONS.md` to ask for STE style and links to `AGENTS.md`. Use `.openwikiignore` to exclude `docs/research/`. Review the output, then decide on the CI job.

## Open questions

1. Can OpenWiki document one subfolder, for example `code/<project>/`, as its own wiki?
2. What is the token cost of `openwiki --init` and `--update` on a repository of this size?
3. Can `openwiki/INSTRUCTIONS.md` make OpenWiki write STE-style prose?
4. How good are the OpenWiki pages for a repository that is mostly YAML and shell?
5. What files does the Claude Code integration write?

## Sources

Primary:

- Karpathy, "LLM Wiki" gist: https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f
- `langchain-ai/openwiki`: https://github.com/langchain-ai/openwiki
- README: https://github.com/langchain-ai/openwiki/blob/main/README.md
- CI example: https://github.com/langchain-ai/openwiki/blob/main/examples/openwiki-update.yml
- Releases: https://github.com/langchain-ai/openwiki/releases
- `vercel-labs/openwiki`: https://github.com/vercel-labs/openwiki

Secondary (the X post only):

- https://venturebeat.com/data/karpathy-shares-llm-knowledge-base-architecture-that-bypasses-rag-with-an
