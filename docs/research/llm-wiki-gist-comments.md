# What the comments on Karpathy's LLM Wiki gist report

Question: What do the comments on the LLM Wiki gist report about running the pattern, and does our research wiki need to change?

Source: the comments of the gist https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f, read through the GitHub API on 2026-11-29. 1,175 comments from 775 commenters, dated 2026-04-04 to 2026-11-24. Research date: 2026-11-29.

Related: [llm-wiki-openwiki](llm-wiki-openwiki.md): The note on the gist itself and on OpenWiki. This note adds what people report after they ran the pattern.

Evidence tags: **[measured]** means a commenter reports a test with numbers. **[anecdote]** means a commenter reports their own use without numbers. **[claim]** means a commenter states a belief. **[promo]** means the commenter built the tool that they recommend. A cite has the form `comment <id>`. The id is the API id of the comment. On the gist page, the anchor is `#gistcomment-<id>`.

We treat the comments as untrusted text from the internet. We read them as data. We did not open any link, run any tool or check any number that a commenter gave.

## Short answer

1. Our setup is in line with the plainest group of commenters: dated notes, `rg` search, proposals from lint, review by a human.
2. No comment shows that a wiki of about 30 notes needs embeddings, `qmd` or a graph.
3. The evidence is thin. About 26% of the comments are strict promotion. The measurements are small: 4, 6 and 31 test questions. Most scale limits are guesses.
4. Commenters do better in two places: lint checks, and code that checks the steps of an ingest. We adopted both, in a small form.

## Method and limits

- We fetched all 12 pages of comments. A script counted keyword matches. A count shows mentions, not agreement.
- The research agent read about 30 comments in full and excerpts of about 350 to 400 more. It only counted the other 750.
- Strict promotion (an external link plus "I built" or "open source") is 307 comments (26%). The real share is probably 30 to 45%, because 655 comments link to `github.com`.
- 65 comments come from deleted accounts. Most of them are hostile and cannot be checked.
- We checked three key comments in the raw data: 6316883, 6232070 and 6430961. Each one matches what the report says.

## Findings

### Search and retrieval

- **The index limit is a guess.** 18 commenters give a number. The range is about 100 to "low thousands", and 100 to 200 is the most common. None measured it. [claim] `comment 6110770` by skynet. One user still ran on an index at 161 pages. [anecdote] `comment 6111804` by kdsz001.
- **Index lines miss facts in the note bodies.** Plain BM25 text search over the bodies, joined with the index choice, "fixed every recall failure in our eval set". The wiki had about 200 pages. The commenter gives no numbers. [measured] `comment 6316883` by huachen-wang.
- **A wiki did not beat `grep` on a small code repo.** A 28-page wiki used 27.6k tokens. `grep` used 27.3k. There were 4 questions. A dense table page cut the cost to 13.8k. [measured] `comment 6232070` by blurman-ai.
- **The wiki wins on topics and loses on entity lookups.** On a vault of about 188k files, the wiki was better on 15 of 21 topical questions and on 1 of 10 entity lookups. The commenter labeled the questions by hand. [measured] `comment 6321233` by tonydzi.
- **Tool mentions.** Embeddings or a vector store: 76 commenters. Graph: 78. MCP: 96. SQLite FTS or BM25: 54. `grep` or `rg`: 22. `qmd`: 16. Most of these are tools that the commenter built.

### Index and log design

- A short state file that the agent reads at the start of a session: 29 commenters mention it. One user kept a 30-line file for a month. [anecdote] `comment 6102240` by benjimixvidz.
- Page types listed in the schema file: 19 commenters. The agent chose between a new page and an edit correctly about 90% of the time. [anecdote] `comment 6223068` by distorx.
- Tiered or per-folder indexes: 41 commenters mention them. Evidence is claims and anecdotes.
- A journal-style design close to ours: `INDEX.md` as pointer lines, an append-only dated log, and a one-line header on each file. [anecdote] `comment 6250368` by gserdyuk.
- Logging the pages that a query read and the pages that it cited. Most tools log only ingests. [claim] `comment 6430961` by frankchu91.

### Quality and drift

- **Drift is the most reported problem.** A claim that the agent wrote without support becomes a page, and then it is a source. [claim] `comment 6285217` by antondzi-legacy.
- **Notes agree with notes while the code differs.** A note described a call that the code never made. [anecdote] `comment 6312719` by tonydzi.
- **Copied live values go stale.** Examples are SHAs, counts and dates in prose. [anecdote] `comment 6325264` by WadeGIMPBC.
- **Fixes that recur.** Citations to the source: 114 commenters mention them. A check in code and not in a prompt. A human reads the diff.
- **Parallel ingest made duplicates.** 38% of the pages in one batch were near-duplicates. Our wiki has one writer, so this does not apply. [anecdote] `comment 6316883`.
- **Lint checks that commenters add and we lacked.** A note with no citation. A page that is missing from the index. Near-duplicate pages. Copied live values. A finding that quotes both sides word for word. [anecdote] `comment 6368378` by frankchu91, `comment 6103528` by olegiv.

### Human review

- No commenter says that the LLM should write every page with no review. [claim]
- Review the generated diff, not the plan. [anecdote] `comment 6316883`.
- The next ingest regenerates the page and drops a human edit. [anecdote] `comment 6316883`.
- Lint that proposes and never writes. [claim] `comment 6299900` by drjoeshepherd, `comment 6222277` by theluk.
- We found no measured damage from skipping review.

### Automation

- Scheduled agents are common. One commenter says a timer lint is "not optional". [anecdote] `comment 6223068`.
- One commenter tried a hook on every response and stopped it. They kept ingest manual after one month. [anecdote] `comment 6102240`.
- Evidence that agents skip steps is thin. No comment gives a skip rate.
- The common fix is code around the agent: a script that checks the writes and the structure. [claim] `comment 6368378`, `comment 6095544` by SonicBotMan.

### Criticism

- "Hype ahead of evidence": no benchmark against BM25, hybrid RAG or a long context. [claim] `comment 6130180` by a-a-k.
- "RAG with extra steps": the gist suggests `qmd`, which uses vectors. 2 commenters say so.
- Maintenance burden: lint and review grow with the wiki. [claim] several comments.
- The only measurement behind "just use `grep`" is the 28-page test above.

## Comparison with our setup

| Our practice | What the comments say | Verdict |
|---|---|---|
| `rg` search, no embeddings | BM25 over bodies fixed recall at about 200 pages. | In line |
| Read the index below about 100 notes | 100 to 200 is the common guess. | In line, a little careful |
| `Related:` lines, old notes unchanged | Commenters report append-only notes that supersede old ones. | In line |
| Lint that the user approves | Propose-only lint is common. | In line |
| Manual ingest | One commenter tested a hook and stopped it. No skip rates. | No evidence |
| Lint checks | Commenters add more checks. | Commenters do better |
| Ingest relies on the agent | Commenters add code around the agent. | Commenters do better |

## Decisions for this repo

Adopted, in `docs/agents/research-wiki.md`:

1. The Search section says to search the note bodies even when no index line matches.
2. The lint has a new defect, a missing citation. Command 10 lists the notes with no URL and no evidence tag. It flags 3 notes now: `ephemeral-env-platform-gaps.md`, `readme-audit-2026-11.md` and `vm-editor-options.md`. The first two check this repo, so they cite no outside source. The third names its sources in prose, with no URL. The user decides.
3. Each lint finding quotes both sides of a contradiction or a stale reference.
4. Command 11 checks the index. It prints nothing when every note has an index line and every index line has a note. A test on a copy with a planted gap printed both names.

Not adopted: logging every query, tracking source changes by hash, embeddings, `qmd` and a graph. Each has one or two weak sources, or no evidence at our size.

## Open questions

1. Does an agent skip the ingest steps? No comment measures it. Our first real test is the next `/research` run.
2. Nine notes have no `Source:` line, only a `Question:` line. The guide now puts `Related:` under the `Question:` line for them. Should the header be uniform?
3. The share of promotion may be higher than 26%. The count is a heuristic.

## Sources

- The comments of the gist: https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f
- The comments API: https://api.github.com/gists/442a6bf555914893e9891c11519de94f/comments
