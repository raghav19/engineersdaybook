#!/usr/bin/env bash
# Blocks a commit when a changed research note has no index line or no log entry.
# Steps: docs/agents/research-wiki.md, section Ingest.
set -euo pipefail

fail=0
for f in "$@"; do
  n=$(basename "$f")
  grep -qF "]($n)" docs/research/index.md || { echo "$f: add a line to docs/research/index.md (Ingest step 3)."; fail=1; }
  grep -qF "\`$n\`" docs/research/log.md || { echo "$f: add an entry to docs/research/log.md (Ingest step 4)."; fail=1; }
done
exit "$fail"
