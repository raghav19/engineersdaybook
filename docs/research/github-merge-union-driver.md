# The union merge driver of git, and the server-side merge of GitHub

Question: `docs/research/index.md` and `docs/research/log.md` get a merge conflict each time a docs PR merges, because two PRs add lines at the same place. Can `merge=union` in `.gitattributes` remove these conflicts? Does GitHub use it for the conflict status of a PR, the merge button and "Update branch"? What does a union merge do to the two files? (#717)

Source: read on 2026-12-15. `Documentation/gitattributes.adoc` of `git/git` at `master` (the section "Built-in merge drivers"). GitHub Community discussion https://github.com/orgs/community/discussions/9288 . The issue https://github.com/oracle/graalvm-reachability-metadata/issues/9601 . The PR https://github.com/kubernetes/kubernetes/pull/70576 . A local merge with git 2.47.3 in the agent sandbox. The proxy blocked `git-scm.com`, so the git docs come from the source repo.
Related: [github-actions-bot-commits-on-pull-requests](github-actions-bot-commits-on-pull-requests.md): a workflow that merges `main` into a PR branch pushes a bot commit. That note tells why the push must use a GitHub App token, not `GITHUB_TOKEN`.

Evidence tags: **[doc]** the git docs. **[issue]** a GitHub issue, PR or discussion. **[measured]** a local test in the agent sandbox on 2026-12-15. **[inference]** a conclusion that no source states.

## Answer

1. GitHub does not use `merge=union` on its server. A PR with a conflict only in a union file still shows as conflicting. The merge button, "Update branch" and `gh pr merge` fail on it. [issue]
2. git uses `merge=union` in each local `git merge`. So a workflow that runs `git merge origin/main` on a PR branch and pushes the result removes the conflict. An action that calls the "Update branch" API of GitHub does not, because that API is the server-side merge of item 1. [measured] [inference]
3. A union merge keeps a line that both sides have only once. In `log.md`, the earlier entry loses its closing line ``- `index.md`: added a line.`` and the blank line before the next heading. [measured]
4. A union merge only acts on the files that `.gitattributes` names. A conflict in a `Related:` line of another note stays. [measured]

## Facts

| # | Fact | Evidence |
|---|---|---|
| 1 | The git docs say that `union` runs a "3-way file level merge for text files, but take lines from both versions, instead of leaving conflict markers". They warn: "This tends to leave the added lines in the resulting file in random order and the user should verify the result." | [doc] |
| 2 | The community request "Support `merge=union` in .gitattributes file" opened on 2021-12-24. On 2026-12-15 it is "Unanswered", with no reply from GitHub staff. A comment quotes a GitHub Support reply of about 2017: "GitHub doesn't consider user-defined .gitattributes files". | [issue] discussion 9288 |
| 3 | On 2026-08-29, oracle/graalvm-reachability-metadata reported a PR as `mergeable: CONFLICTING` with `merge=union` on both sides. `gh pr merge --squash` failed: "the merge commit cannot be cleanly created". A local `git merge-tree --write-tree` of the same commits exited 0. | [issue] 9601 |
| 4 | Kubernetes PR 70576 (2018) proposed to remove the union driver "since GitHub doesn't support it". It closed without a merge, because the driver still helps a local merge. | [issue] 70576 |
| 5 | The merge of `main` (with #711) into #712, with `merge=union` for `index.md` and `log.md`: no conflict in these two files. The conflicts in `hashicorp-terraform-agent-skills.md`, `terraform-custom-conditions.md` and `terraform-plan-spec-check-tools.md` stayed. | [measured] |
| 6 | In the same merge, `index.md` kept both new lines. `log.md` kept both entries, the entry of the PR branch first. The entry of the PR branch had no closing `index.md` line and no blank line before the heading of the next entry. | [measured] |

## Why the log loses lines

Each log entry starts with a blank line and ends with ``- `index.md`: added a line.``. Both sides of the merge have these two lines at the same place. git puts a shared line before or after the conflict, not in it, so the union of the conflict has it only once. [inference]

A log format with no shared closing line keeps each entry complete. The blank line before a heading stays shared. [inference]

## For the harness (#717)

- `.gitattributes` with `merge=union` helps each local merge: the agent, the owner and a workflow. [inference]
- The conflict status on GitHub stays until a commit with the merge is on the PR branch. So the harness needs a workflow that merges `main` into each open PR branch with `git` and pushes. [inference]
