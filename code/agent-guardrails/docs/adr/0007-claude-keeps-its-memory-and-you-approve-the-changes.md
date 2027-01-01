---
status: accepted
---

# Claude keeps its memory, and you approve the changes

Claude keeps its memory between sessions. At each start, the start script compares the memory with the last approved copy and shows only the difference. "Yes" makes the changed memory the approved copy. "No" puts the approved copy back.

The script runs before nono starts. nono hides the folder of the approved copy, so Claude cannot change it.

## Why

Claude needs its memory to be useful. But a hidden instruction can make Claude save a wrong fact, and each later session then reads it. A person can see such a line, and no tool finds it reliably.

## Rejected

- **Delete the memory at each start.** It is safe, but Claude then forgets each useful fact.
- **Keep the memory with no check.** One bad session then changes all later sessions.
- **Claude checks its own memory.** Claude can obey the hidden instruction that wrote the line.

## Consequences

- The start stops for a question when the memory changed. With no change, there is no question.
- A person can approve a wrong memory. It gives Claude no new tool and no token.
- The check is only at the start. A session can still read what it wrote itself.

## What is not tested

- Two sessions that change the memory at the same time.
- A planted memory. It must show at the next start, and "No" must put the approved copy back. PR 10 of [#878](https://github.com/raghav19/engineersdaybook/issues/878) tests this.
