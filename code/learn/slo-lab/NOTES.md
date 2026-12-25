# Notes

How the learner works:

- The learner understands the concepts. Start from practice, and do not explain the definitions again. See `learning-records/0001-concepts-known.md`.
- Give one step and at most one question in each message.
- Give a hint when asked, and never the finished rule. The repo holds no solution.
- On 2026-12-25 the learner asked how to get the error budget itself, and how many minutes 99 % allows. Always start from budget = 1 − SLO, and then show it as requests and as minutes. Lesson 2 does this now.

Working notes:

- The lessons use the stylesheet and the quiz script of `code/karpenter-kwok/assets/`.
- The checks passed with a reference solution. They failed with the stubs and with 11 common mistakes (promtool 3.17.0).
- The rules also ran on a real Traefik 3.7.13 with a file route. A refused port gave a 502, and both alerts fired.
- Not tested: `just up` on a real cluster. The sandbox has no Docker. The first host run is the first test.
- In a test file, write a flat series as `0+0x360`. `0x360` can parse as a hexadecimal number.

Ideas for later lessons:

- Partial failures and slow answers with go-httpbin (`/unstable`, `/delay`).
