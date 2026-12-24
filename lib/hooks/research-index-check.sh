#!/usr/bin/env bash
# Blocks a commit when a changed research note has no index line or no log entry.
# Steps: docs/agents/research-wiki.md, section Ingest.
set -euo pipefail

# Becomes 1 when a check fails. The loop reports each gap before the exit.
fail=0
# prek passes the changed notes as arguments.
for f in "$@"; do
  # index.md and log.md name a note by its file name, not by its path.
  n=$(basename "$f")
  # -q prints nothing, -F matches plain text. An index line links "](<note>.md)".
  grep -qF "]($n)" docs/research/index.md || { echo "$f: add a line to docs/research/index.md (Ingest step 3)."; fail=1; }
  # A log entry names the note in backticks.
  grep -qF "\`$n\`" docs/research/log.md || { echo "$f: add an entry to docs/research/log.md (Ingest step 4)."; fail=1; }
done
# Exit 1 blocks the commit.
exit "$fail"
