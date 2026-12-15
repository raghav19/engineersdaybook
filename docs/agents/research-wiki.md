# Research wiki

The notes in `docs/research/` form a wiki. Each note is one topic with primary-source citations. `docs/research/index.md` lists every note. `docs/research/log.md` records each ingest and lint run. We adapted the pattern from Karpathy's LLM Wiki gist. The research note `docs/research/llm-wiki-openwiki.md` has the link and the details.

A note records what the sources said on its research date. Leave the findings of an old note unchanged. Add a `Related:` line under its `Source:` line instead. Use its `Question:` line when it has no `Source:` line.

## Where this differs from the gist

The gist is an idea file, not a procedure. The operations ingest, query and lint come from it. The steps below are our own. They differ in four ways:

- **Ingest** adds a `Related:` line to an old note. The gist has the LLM update the related pages.
- **Search** replaces the gist's query. It uses `rg`, and it does not file answers back into the wiki.
- **Lint** adds two defect types, broken link and silent replacement. It has no check for gaps. The user chooses which findings to correct.
- **Sources:** the notes cite outside sources directly. The gist keeps a `raw/` folder of sources.

## Search

Run these steps before you research a topic.

1. Count the index lines with `rg -c '^- \[' docs/research/index.md`. With fewer than 100 lines, read `docs/research/index.md`. With more, search it with command 6.
2. Run command 1 for each key term of the topic and for its synonyms. Run it even when no index line matches. The index lines are short, and a fact can sit only in a note body. Run command 2 when you get more than 5 hits.
3. Read the matching lines (command 3) and the question of each promising note (command 4). Open a note in full only when it bears on the topic.
4. You finish this section when you list each related note, or you state that none exists.

Take the commands from this list. Quote each pattern, and join synonyms with `|`. Pipe `rg` into `sort`, `head` or a `for` loop. In Claude Code, `rg` is a shell function, so `xargs rg` fails.

```sh
# 1. List the notes on a topic. The globs skip the index and the log.
rg -li "<term>|<synonym>" -g '!index.md' -g '!log.md' docs/research

# 2. Rank the notes by the number of matching lines.
rg -ci "<term>|<synonym>" -g '!index.md' -g '!log.md' docs/research | sort -t: -k2 -nr | head

# 3. Show the matching lines of one note, with line numbers.
rg -i -n -m3 "<term>" docs/research/<note>.md

# 4. Read the question and the source of one note.
rg -m2 "^(Question|Source):" docs/research/<note>.md

# 5. List the notes that contain two terms.
for f in $(rg -li "<a>" -g '!index.md' -g '!log.md' docs/research); do rg -qi "<b>" "$f" && echo "$f"; done

# 6. Search the index only.
rg -i "<term>" docs/research/index.md

# 7. Read the log: the latest entries, the lint runs, the lines about one note.
rg "^## \[" docs/research/log.md | tail -5
rg "^## \[.*\] lint" docs/research/log.md
rg -n "<note>.md" docs/research/log.md

# 8. Find the notes that cite a path or an AGENTS.md section.
rg -n "<path>|AGENTS.md section [0-9]+" docs/research

# 9. List the Related lines.
rg -n "^Related:" docs/research

# 10. List the notes that cite no URL and no evidence tag. Add a word to the tag list when a note uses a new tag.
rg --files-without-match -e 'https?://' -e '\[(repo|doc|docs|src|primary|measured|inference|spike|search|issue|advisory)\b' --max-depth 1 -g '*.md' -g '!index.md' -g '!log.md' docs/research

# 11. Check the index. The loops print the names that do not match, and print nothing when the index is complete.
for f in docs/research/*.md; do n=${f##*/}; case $n in index.md|log.md) continue;; esac; rg -q "\]\($n\)" docs/research/index.md || echo "no index line: $n"; done
for n in $(rg -o '\]\(([a-z0-9-]+\.md)\)' -r '$1' docs/research/index.md); do [ -f "docs/research/$n" ] || echo "no note: $n"; done
```

## Ingest

Run these steps after you add or edit a note in `docs/research/`.

1. Run the Search section for the topic of the new note. List each note on the same topic or with shared facts. You finish this step when each related note is on your list, or you state that none exists.
2. Compare the new note with each related note. Take each claim of a related note that the new note agrees with, corrects or replaces. Add this line under the `Source:` line (or the `Question:` line) of the related note: `Related: [<new-note>](<new-note>.md): <how it relates>`. You finish this step when each such claim has a `Related:` line.
3. Add one line to `docs/research/index.md`, in the theme section that fits. Create a section only when no theme fits. You finish this step when command 11 prints nothing.
4. Append an entry to `docs/research/log.md`: `## [YYYY-MM-DD] ingest | <title>`. Under it, list the notes that you changed, but not `index.md`. Put the line of the new note last: ``- `<new-note>.md`: new note.`` Two entries then end on different lines, so the union merge of `.gitattributes` keeps each entry complete (`docs/research/github-merge-union-driver.md`).

## Lint

Run these steps when the user asks you to lint the research notes.

1. Check each note against these defects:
   - **Contradiction.** Two notes give different values for the same fact (a version, a date, a decision).
   - **Stale reference.** A note cites a path, a command or an `AGENTS.md` section number that no longer matches the repo. Find them with commands 8 and 9 of the Search section. Check each one with `ls` or `Read`.
   - **Broken link.** A relative link points to a file that does not exist.
   - **Orphan.** A note has no index line, or an index line points to no note. Run command 11.
   - **Silent replacement.** A newer note reverses the decision of an older note, and the older note has no `Related:` line.
   - **Missing citation.** A note has no URL and no evidence tag. Run command 10. A status note or an audit can be correct without a citation: report it, and let the user decide.
2. Write the findings as a list. Give each finding the file, the line, the defect and the evidence. Quote both sides of a contradiction or a stale reference word for word. You finish this step when each check ran on each note, and the list is complete or says "none".
3. Show the list to the user. Ask which findings to correct. Do not correct a finding that the user did not accept.
4. Correct each accepted finding. For a contradiction, check the primary source and correct the wrong note. Add a `Related:` line to the other note.
5. Append an entry to `docs/research/log.md`: `## [YYYY-MM-DD] lint | <number> findings, <number> corrected`.

## Scope

The wiki holds notes that cite outside sources. Rules and reasons belong in `AGENTS.md`, `docs/agents/` and the ADRs of a project. A map of the code belongs in the docs of the project.
