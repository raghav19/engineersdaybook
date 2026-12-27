# Issue tracker: GitHub

Issues are on `raghav19/engineersdaybook`. Use the GitHub MCP tools. The sandbox has no `gh`. Create issues only in this repo.

| Action | Tool |
|---|---|
| Create, edit, label, assign or close an issue | `mcp__github__issue_write` |
| Read an issue, its comments, labels or sub-issues | `mcp__github__issue_read` |
| List or search issues | `mcp__github__list_issues`, `mcp__github__search_issues` |
| Comment | `mcp__github__add_issue_comment` |
| Create a sub-issue | `mcp__github__issue_write` with `parent_issue_number` |
| Make an existing issue a sub-issue | `mcp__github__sub_issue_write` with the issue ID, not its number |

- **Labels:** `labels` replaces the full list. Read the labels first, then send all of them.
- **Close:** add a comment with the reason, then set `state` and `state_reason`.
- **Blocking:** no tool writes the native link. Put `Blocked by: #<n>, #<n>` at the top of the body. An issue is ready when each blocker is closed.
- **PRs as a request surface: no.** The skill `triage` reads this line.

## Wayfinder

The skill `wayfinder` uses these names:

- **Map:** one issue with the label `wayfinder:map`.
- **Ticket:** a sub-issue of the map with the label `wayfinder:<type>`. The types are `research`, `prototype`, `grilling` and `task`.
- **Next ticket:** the first open sub-issue in map order with no open blocker and no assignee.
- **Claim:** assign the ticket to the user before you start.
- **Resolve:** comment the answer, close the ticket, then add a short link to "Decisions so far" in the map.
