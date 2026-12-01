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
- We left these as dated records: cited files that moved or no longer exist (`.sandbox/`, `.msb/`, `.sbx/`, `clusters/kind/`). Four handoff files that `remote-buildkit-for-agent-sandbox.md` cites were never committed.
- Dropped one finding: `agent-substrate.md` gives the tag date of `v1.0.12`, and two other notes give the release date.

## [2026-11-29] ingest | Four notes that arrived from main

- Added index lines for `agent-sandbox-egress-survey.md`, `agent-sandbox-memory-footprint.md`, `agent-sandbox-read-egress-scope.md` and `terminal-mermaid-rendering.md`. They reached `main` while the research wiki was in review.
- Did not compare them with the older notes. We added no `Related:` line for them yet.

## [2026-11-29] ingest | What the comments on Karpathy's LLM Wiki gist report

- Added `llm-wiki-gist-comments.md` and its index line.
- Added a `Related:` line to `llm-wiki-openwiki.md`.
- Changed `docs/agents/research-wiki.md`: a body-search sentence, a missing-citation defect, quoted findings, and the commands 10 and 11.
- Found 9 notes with no `Source:` line. The guide now uses the `Question:` line for them. The headers are not changed.

## [2026-12-01] ingest | What the triggers of agent-ops send

- Added `agent-ops-trigger-contracts.md` and its index line.
- Found no related note. The notes on a Flux `Receiver` and on a read-only kubeconfig do not share a claim with it. No `Related:` line changed.

## [2026-12-01] ingest | Bookinfo and Boutique facts in the agent-ops note

- Changed `agent-ops-trigger-contracts.md`: two findings on the manifests, and the Istio gap became a Traefik gap.
- Changed the index line of the note.
- Found no related note. No `Related:` line changed.

## [2026-12-01] ingest | Two notes that the agent-ops platform cites

- Added `agentic-aiops-k3s.md` and `helm-breaking-chart-bump.md`, with their index lines. A new index section, Agent ops, holds the first note.
- Added a `Related:` line to `agent-substrate.md`. Both notes say that kagent 1.x runs on Substrate.
- Found no related note for `helm-breaking-chart-bump.md`.
