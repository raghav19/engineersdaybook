# Agent sandbox: prmt and skim in place of starship and fzf

Question: Can prmt (prompt) and skim (fuzzy finder) replace starship and fzf in the agent sandbox, driven by mise? Does the shell cache stay? What does each choice cost under gVisor?

Source: prmt v0.7.0 (README, `Cargo.toml`, `src/modules/git.rs`, release assets), skim v5.9.0 (README, release assets, `sk --help`), mise 2026.12.3 (registry, install test), starship 1.27 (generated `starship.bash`). Research date: 2026-12-06.

Related: [agent-sandbox-memory-footprint](agent-sandbox-memory-footprint.md): it says each bash loads `starship init` and `fzf --bash`. This note replaces that line.
Related: [agent-sandbox-shell-completion-cost](agent-sandbox-shell-completion-cost.md): on `runc`, the skim bindings cost much more than 5 ms. The sandbox now cuts the `**` completion.

Evidence tags: **[primary]** means the claim comes from the project that owns the tool. **[repo]** means the claim comes from a file in this repo. **[measured]** means a measurement in the running agent container, with the host load average at about 8 on 16 cores. **[inference]** means a conclusion that this note did not test.

## Verdict

Yes. Use prmt and skim. Keep a small mise cache. Drop the starship and fzf cache files.

1. prmt costs one process start for each prompt and no process for each command. Starship costs a start for each prompt, and a `starship time` start for each command. [measured]
2. The mise cache stays. Without it, each shell starts mise twice, about 2.2 s. The cache costs about 0.04 s. [measured]
3. skim needs no run-time cache. `sk --shell bash --shell-bindings` prints a static file. The image build writes it once. [measured]
4. The old prompt hung under VS Code shell integration. The new setup does not. [measured]

## Findings: the tools

| Claim | Source |
|---|---|
| prmt v0.7.0 has an MIT licence. Its release date is 2026-07-16. The last push is 2026-07-22. | [primary] GitHub API |
| prmt reads the git branch in process with `gix` by default. The release build uses the default features. It runs `git status` only as a fallback. | [primary] `Cargo.toml` features, `src/modules/git.rs`, `release.yml` |
| The git type `short` is the branch only. The type `full` adds the status marks and reads the status. | [primary] `src/modules/git.rs:298-345` |
| prmt has no completion command. It wraps the escapes for bash with `--shell bash`. | [primary] `prmt --help` |
| skim v5.9.0 has an MIT licence. It ships static `musl` and `gnu` builds. | [primary] GitHub API, release assets |
| skim has the same bindings as fzf: Ctrl-T, Ctrl-R, Alt-C and `**` completion. | [primary] README, "Shell Bindings" |
| The skim bindings start `sk` at full height, on the alternate screen. The fzf bindings used `--height 40%`. `SKIM_DEFAULT_OPTIONS="--height 40%"` makes `sk` draw inline and erase its lines on exit. The fzf bindings also set `--min-height 20+`, a panel of 22 rows. `--min-height 22` gives `sk` the same height on terminals of 24, 30 and 60 rows. The result order for a query still differs from `fzf --scheme=history`. | [measured] skim 5.9.0, fzf 0.75.0, pseudo-terminal |
| `sk --shell bash --shell-bindings` prints completions and key bindings. The file is 29.7 KB, the same as the two shipped files together. | [measured] |
| mise installs both from a plain config: `skim = "5.9"` (aqua) and `"github:3axap4eHko/prmt" = "0.7"` (github). It picks the `gnu` build for both. | [measured] on the host, scratch data folder |
| The image is Debian 13 with glibc 2.41. The prmt `gnu` build comes from Ubuntu 24.04 (glibc 2.39). | [measured] `ldd --version`, [primary] asset name. Not run in the image. |
| The builder proxy allows `github.com`, `api.github.com` and `*.githubusercontent.com`. | [repo] `policy/builder.yaml:39-41` |

## Findings: cost under gVisor

In-process timers, 7 runs, in ms (min / median / max). The home folder and the root file system are `9p` mounts.

| Step | Old | New |
|---|---|---|
| Source the starship init | 107 / 384 / 1124 | not needed |
| Source the key bindings | fzf 1 / 5 / 6 | skim 2 / 5 / 57 |
| Render one prompt | starship 1259 / 1551 / 2695 | prmt `short` 78 / 481 / 1385 |
| Render one prompt with git status | not measured | prmt `full` 844 / 1242 / 2068 |
| `starship time` start, once for each command | 58 / 181 / 1086 | none |
| mise `activate` and `hook-env` run live | 622 / 2251 / 4651 | the cache: about 41 |

The cache also puts the real tool folders before the shims in `PATH`. A shim start costs about 1 s. A real binary costs about 0.1 s. [measured]

## Findings: the hang

- `source ~/.profile` runs `.bashrc` again. With starship and VS Code shell integration, the next prompt never appears and the shell does not answer. [measured] A stricter test: after the second source, wait for the next prompt, then run a second command.
- mise only, mise with skim, and mise with skim and the prmt prompt all draw the next prompt and answer. [measured]
- The mechanism is [inference]: starship wraps the `PROMPT_COMMAND` of VS Code, and the VS Code wrapper calls `starship_precmd`. The two call each other.
- An earlier test used a matcher that did not fit the VS Code escape sequences. Its "HUNG" results for the non-starship setups were wrong. The stricter test replaced them.

## Not tested

- A build of the image with the new `dev.toml`. The `postinstall` hook and the `gnu` prmt binary have no test in the image.
- A new container with the new `.bashrc`. The test used a scratch home with a test-only `PATH` line. In the image, the mise cache provides that `PATH`.
- The VS Code window of the user. The tests used a pseudo-terminal and the VS Code integration script.
- The host load made the numbers vary by 3 times between runs. Use the order of the results, not the exact values.
