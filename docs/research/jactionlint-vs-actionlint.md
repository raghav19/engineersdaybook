# jactionlint or actionlint for the workflow hook

Question: which linter checks `.github/workflows` in the prek hook: actionlint or its fork jactionlint?
Source: read on 2026-12-10. The releases of https://github.com/rhysd/actionlint and https://github.com/jdx/jactionlint . The README of jactionlint at commit `cab3776`: https://github.com/jdx/jactionlint/blob/main/README.md . The output of `mise registry` and `mise exec actionlint@1.7.12` (mise 2026.12.3).
Related: [agent-harness-controls](agent-harness-controls.md): rank 6 measures 10 findings of the `default` profile on the workflows of this repo.

## Answer

Use jactionlint with the profile `correctness`. That profile has the checks of actionlint. mise marks `actionlint` as deprecated and names jactionlint. jactionlint gets releases each week or two. actionlint had its last release in March 2026.

## Facts

| Fact | Source |
|---|---|
| mise prints: "actionlint is deprecated: jactionlint is an actively maintained fork of actionlint with upstream fixes merged. Run `mise use jactionlint` instead." | [measured] `mise exec actionlint@1.7.12` |
| The mise backends: `actionlint` is `aqua:rhysd/actionlint`. `jactionlint` is `aqua:jdx/jactionlint` (also `github:` and `packslip:`). | [measured] `mise registry` |
| The latest actionlint is `v1.7.12`, of 2026-03-30. | [primary] actionlint releases |
| The latest jactionlint is `v2.7.1`, of 2026-12-05. `v2.4.0` to `v2.7.1` came out between 2026-10-29 and 2026-12-05. | [primary] jactionlint releases |
| jactionlint "started as a fork of actionlint and covers its checks". Its security rules follow the audits of zizmor. | [primary] README |
| The profiles are `correctness` (the checks of actionlint and the bug detectors of jactionlint), `default` (also the security and policy rules) and `pedantic`. With no config, `default` applies. | [primary] README, "Adopt it on an existing repository" |
| `profile:` in `.github/jactionlint.yaml` sets the profile. jactionlint also reads the config file of actionlint. | [primary] README |
| With file names, jactionlint checks only those files. It exits with status 1 when a finding of level `error` is left. | [primary] README, "Quick start" |
| The checks use no network. Only `--online` asks GitHub. | [primary] README |

## Not checked

- The result of jactionlint on the workflows of this repo. The sandbox cannot install a tool outside the image.
- The findings of the `default` profile on this repo, before a move to that profile.
