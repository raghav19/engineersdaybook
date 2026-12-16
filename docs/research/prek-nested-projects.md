# prek nested projects: one hook run for each module

Question: Can prek call a hook one time for each changed module, with no loop in the hook script? How does prek treat a `prek.toml` inside a folder of another project?

Source: read on 2026-12-16. The prek docs at tag `v0.6.1`, `docs/monorepos.md`. The pre-commit-terraform source at commit `b9e409b` (v1.109.5), `hooks/_common.sh`, function `common::per_dir_hook`. Test runs with prek 0.6.1 on `code/gpu-inference/modules/storage/s3/prek.toml` in PR #761.

Evidence tags: **[primary]** means the docs or source of the project. **[measured]** means a run in the sandbox. **[repo]** means a file in this repo.

Related: [prek-builtin-pattern-hooks](prek-builtin-pattern-hooks.md): the workspace line of that note, with the rules for nested projects.

## Answer

- prek calls a hook one time with all the changed files that its `files` pattern selects. `files` only filters. It does not split the call by folder [primary][measured].
- pre-commit-terraform makes its "one run for each folder" in its own script. `common::per_dir_hook` takes `dirname` of each file, keeps each folder once with `sort -u`, and runs the hook for each folder, in parallel [primary].
- Each folder with a `prek.toml` is a project. A project can hold more nested projects. Quote: "Each directory containing a config is a **project** and can contain further nested projects." [primary]
- "Hooks run in their project's directory. The filenames they receive and the `files` / `exclude` patterns are relative to that directory." [primary]
- "A child config adds checks; it does not override its parent." So the hooks of `code/gpu-inference/prek.toml` also check the files of a module that has its own `prek.toml` [primary][measured].
- `orphan = true` in a child config removes its files from the hooks of the parents [primary].
- So a `prek.toml` in each module, with `pass_filenames = false`, runs the hook one time for each changed module, in that module folder. The script then needs no loop and no path [measured].
- `prek list` shows each hook as `<project path>:<hook id>`, for example `code/gpu-inference/modules/storage/s3:code-validate` [measured].
- Trade-off: a module with no `prek.toml` gets no run of these hooks, and prek does not warn [measured].
- This repo uses it for the contract hooks of each module: `modules/<group>/<block>/prek.toml` runs `spec-validate.sh` and `code-validate.sh` (PR #761) [repo].
