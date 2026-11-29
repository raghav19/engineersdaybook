# Research log

Append-only. One entry for each ingest or lint run. Use the heading form `## [YYYY-MM-DD] ingest|lint | <title>`. Find entries with `grep '^## \[' docs/research/log.md`.

## [2026-11-29] ingest | LLM wikis: Karpathy's LLM Wiki and OpenWiki

- Added `llm-wiki-openwiki.md`.
- Created `index.md` with one line for each of the 26 earlier notes.
- Added `docs/agents/research-wiki.md` for the operations ingest and lint, and a pointer in `AGENTS.md` section 17.

## [2026-11-29] lint | 17 findings, 8 corrected

- Ran the lint over the 26 earlier notes. The checks for broken links and orphans found nothing.
- Corrected a stale `AGENTS.md` section number and the `ty` pin location in `python-conventions.md`, and a wrong claim in `kubernetes-agent-sandbox.md`.
- Added `Related:` lines to `manifest-diff-ci.md`, `mcp-client-workload-identity.md`, `vm-editor-ttt.md`, `vm-editor-options.md` and `agent-sandbox-devcontainer-spike.md`.
- Corrected two lines of `index.md` that repeated replaced verdicts.
- Left as dated records: cited files that moved or no longer exist (`.sandbox/`, `.msb/`, `.sbx/`, `clusters/kind/`) and four handoff files cited by `remote-buildkit-for-agent-sandbox.md` that were never committed.
- Dropped one finding: `agent-substrate.md` gives the tag date of `v1.0.12`, and two other notes give the release date.

## [2026-11-29] ingest | Four notes that arrived from main

- Added index lines for `agent-sandbox-egress-survey.md`, `agent-sandbox-memory-footprint.md`, `agent-sandbox-read-egress-scope.md` and `terminal-mermaid-rendering.md`. They reached `main` while the research wiki was in review.
- Did not compare them with the older notes. No `Related:` line is added for them yet.
