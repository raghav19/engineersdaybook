# Cost of shell completion in the agent sandbox

Question: What slows a new shell in the agent sandbox, and how can tool completion work without that cost?

Source: measurements on this host on 2026-12-07 (skim 5.9.0, bash-completion 2.16.0, `runc`). The skim script is the output of `sk --shell bash --shell-bindings`: https://github.com/skim-rs/skim . The bash-completion code is `/usr/share/bash-completion/bash_completion` of Debian 13: https://github.com/scop/bash-completion
Related: [agent-sandbox-prompt-and-finder](agent-sandbox-prompt-and-finder.md): it gives 5 ms to load the skim bindings. This note measured about 140 ms on `runc`.

## Answer

The `**<Tab>` section of the skim script caused most of the startup time. Cut that section, and load bash-completion at the first Tab. The median time to the prompt then falls from 136 ms to 22 ms (new image). Each image had 60 runs, with a load average of about 10.

## Facts

| Fact | Tag |
|---|---|
| In the running sandbox, a load of the whole skim script took about 140 ms, as a mean of 20. | [measured] |
| The `**<Tab>` section starts `sed` and `awk` programs in each new interactive shell. The key bindings above it only define functions and keys. | [source] [measured] |
| `sk` 5.9.0 has no flag that prints the key bindings without the `**<Tab>` section. | [source] `sk --help` |
| The VS Code terminal is not a login shell. It does not read `/etc/profile.d`, so it had no bash-completion. Herdr starts login shells. | [measured] [repo] `configs/herdr-config.toml` |
| A call to `_comp_complete_load "$@"` after the load completes the first Tab. `return 124` alone completed only at the second Tab. | [measured] |

## Cost of bash-completion in each new shell

Median of 60 runs, above a bare `bash`.

| Method | Added time |
|---|---|
| Load the library at start | 19 ms |
| Load the library at start, without `/etc/bash_completion.d` | 8 ms |
| Load a saved copy of its functions and variables at start | 10 ms |
| Load the library at the first Tab | 0 ms |

A saved copy still costs time, because bash parses about 3000 lines in each shell. [inference]

## Not checked

- A login shell still loads bash-completion at start, from `/etc/profile.d`.
- The VS Code window of the user. The tests used a pseudo-terminal and the VS Code integration script.
