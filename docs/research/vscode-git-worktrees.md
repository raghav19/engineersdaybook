# VS Code and git worktrees

Question: where must the agent worktrees be so that VS Code shows them? Can they be inside `.git/`?
Research date: 2026-12-09. VS Code `main` at commit `2f1e441`.
Source: the git extension and the SCM contribution of VS Code.

## Answer

Put the worktrees in `<repo>.worktrees/<slug>`, next to the clone. VS Code uses this folder for the worktrees that it creates. VS Code lists a worktree at any path, but not a worktree inside `.git/`. The Worktrees section is off by default. Turn on `scm.repositories.explorer` and set `scm.repositories.selectionMode` to `single`.

## Facts

- VS Code does not run `git worktree list`. `getWorktreesFS()` reads each `gitdir` file in `.git/worktrees/`. [src] https://github.com/microsoft/vscode/blob/2f1e4418c6046569ca35889667f398c6d87bb648/extensions/git/src/git.ts
- It gets the worktree path with `gitdirContent.replace(/\/.git.*$/, '')`. The regex removes all text from the first `/.git`. For `<repo>/.git/wt/x/.git` the result is `<repo>`, the main worktree. [src] same file. [measured] with `node`.
- The list has no filter by path, by git-ignore or by a hidden folder. It skips only entries that are not folders, or that have missing files. [src] same file, and `getWorktreeDetails` in https://github.com/microsoft/vscode/blob/2f1e4418c6046569ca35889667f398c6d87bb648/extensions/git/src/repository.ts
- The Worktrees group of the Repositories view comes from `getWorktreeDetails()`. It hides no worktree. It sorts the main worktree first, then by name. [src] https://github.com/microsoft/vscode/blob/2f1e4418c6046569ca35889667f398c6d87bb648/extensions/git/src/artifactProvider.ts
- `scm.repositories.explorer` has the default `false` and the tag `experimental`. It "only works when" `scm.repositories.selectionMode` is `single`. The default of that setting is `multiple`. [src] https://github.com/microsoft/vscode/blob/2f1e4418c6046569ca35889667f398c6d87bb648/src/vs/workbench/contrib/scm/browser/scm.contribution.ts
- When VS Code creates a worktree with no stored root, the path is `` path.join(path.dirname(this.root), `${path.basename(this.root)}.worktrees`, worktreeName) ``. [src] https://github.com/microsoft/vscode/blob/2f1e4418c6046569ca35889667f398c6d87bb648/extensions/git/src/repository.ts
- `git.detectWorktrees` opens worktrees as repositories, up to `git.detectWorktreesLimit`. [src] https://github.com/microsoft/vscode/blob/2f1e4418c6046569ca35889667f398c6d87bb648/extensions/git/src/model.ts

## Effect on the sandbox

The branch `sandbox/worktrees-sibling-folder` moves the agent worktrees to `~/engineersdaybook.worktrees/` and turns on the two settings in `.devcontainer/devcontainer.json`.
