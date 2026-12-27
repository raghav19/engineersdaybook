# Python

- Give each `# noqa` and `# type: ignore` a reason in the same comment.
- A script that a recipe or a person runs starts with `#!/usr/bin/env -S uv run --script` and a PEP 723 block. Pin each dependency to an exact version.
- A test that a hook runs gets the git variables of the commit. Before it runs `git init`, `git clone` or `git config`, unset each name that `git rev-parse --local-env-vars` prints. Without this step, git writes to the real clone. Example: `.devcontainer/configs/claude-hooks/tests/commit-on-stop-test.py`.
- The reasons for each pin are in `docs/research/typer-ty-tools.md`.
