# prek builtin pattern hooks for one-regex rules

Question: Which rules can `prek.toml` check with no script file? How does a builtin pattern hook take its regex, and what does it print?

Source: run on 2026-12-16 in the agent sandbox with prek 0.6.1. `prek util list-builtins` and `prek validate-config`. Test runs of the hooks of PR #757 on `code/gpu-inference/`. The docs site `prek.j178.dev` was blocked by the proxy (PR #758 opens it).

Related: [prek-nested-projects](prek-nested-projects.md): the rules for a `prek.toml` inside another project, and one hook run for each module.

Evidence tags: **[primary]** means the output of the prek binary. **[measured]** means a run in the sandbox. **[repo]** means a file in this repo. **[inference]** means a conclusion that we did not test.

Related: [trivy-terraform-prek-hook](trivy-terraform-prek-hook.md): the upstream Terraform hooks that run in the folder of each changed file.

## Answer

- prek 0.6.1 has builtin hooks that run with no script and no network. Each hook gets its regex in `args` [primary][measured]:
  - `require-pattern` stops a file that does not match. Output: `<file>: file does not match any required pattern`.
  - `deny-pattern` stops a file that matches. Output: `<file>:<line>:<line text>`.
  - `require-filename-pattern` and `deny-filename-pattern` do the same for the file path.
  - Flags: `-i` (no case), `-m` (the regex sees the whole file) [primary].
- Each hook reads only the changed files that its `files` regex selects. `--all-files` reads all of them [measured].
- One id can be used many times in one `repo = "builtin"` block. Give each use its own `alias` and `name`. `prek run <alias>` runs one of them [measured].
- The regex supports a negative lookahead. `^(resource|data) "[^"]+" "(?!(bucket)")` stops each name that is not `bucket` [measured].
- A `prek.toml` in a subfolder (workspace mode) runs its hooks in that subfolder, with the paths relative to it. `__GIT_WORKING_DIR__` of pre-commit-terraform is then the subfolder [measured].
- A pattern hook cannot find a missing file. A check such as "a module has no test" stays in a script [inference].
- Other builtins: `check-toml`, `check-json`, `check-merge-conflict`, `check-case-conflict`, `check-shebang-scripts-are-executable`, `mixed-line-ending`, `trailing-whitespace`, `file-contents-sorter`, `check-commit-trailers` [primary]. prek has no builtin TOML formatter [primary].
- The rules of `code/gpu-inference/` are in `code/gpu-inference/prek.toml` (PR #757, PR #760) [repo]. A rule `command = apply` is not permitted was rejected: `modules/storage/s3/tests/bucket.tftest.hcl` uses `apply` with the mock provider on purpose [repo].
