# Herdr worktrees in the sidebar

Question: how does Herdr show a git worktree in its sidebar? Does a worktree that an agent makes with `git worktree add` show there?
Research date: 2026-12-18. Herdr 0.9.5 docs: `configuration.mdx` (Worktrees) and `cli-reference.mdx` (Worktrees).
Related: [herdr-with-nono](herdr-with-nono.md): an agent in nono has no Herdr socket, so it cannot run `herdr worktree create` or `open`.

## Answer

Herdr shows a worktree only as a Herdr workspace. Herdr makes that workspace when you create or open the worktree through Herdr: the sidebar actions `New worktree` and `Open worktree...`, or the commands `herdr worktree create` and `herdr worktree open`. The docs do not say that Herdr shows a worktree that `git worktree add` made. So you open each agent worktree one time with `Open worktree...` on the repo row.

## Facts

- `[worktrees] directory` sets the root for the checkouts "created from the sidebar". The default is `~/.herdr/worktrees`. Herdr makes `<directory>/<repo>/<branch-slug>`. [doc] https://github.com/herdrdev/herdr/blob/v0.9.5/docs/next/website/src/content/docs/configuration.mdx
- "Worktree actions are available from Git workspace rows." `New worktree` makes a checkout, opens it as a workspace and groups it under the source workspace. [doc] same page.
- "`Open worktree...` lists existing Git worktree checkouts for that repo. Choosing an already-open checkout focuses it, while choosing a closed checkout opens it in the same group." [doc] same page.
- "Worktrees are normal Herdr workspaces with Git checkout provenance." `herdr worktree open [--workspace ID | --cwd PATH] (--path PATH | --branch NAME)` opens an existing checkout. [doc] https://github.com/herdrdev/herdr/blob/v0.9.5/docs/next/website/src/content/docs/cli-reference.mdx
- `Delete worktree checkout...` and `herdr worktree remove` run `git worktree remove`. They do not delete the branch. [doc] both pages.
- Worktree settings "belong to the server where the panes run". The UI action `reload config` reloads them. [doc] configuration.mdx.

## Effect on the sandbox

- `.devcontainer/configs/herdr-config.toml` sets `directory = "/home/agent/engineersdaybook.worktrees"`, the root of the agent worktrees (`AGENTS.md`). A worktree from `New worktree` then goes to `engineersdaybook.worktrees/engineersdaybook/<branch>`. That is one level deeper than an agent worktree (`engineersdaybook.worktrees/<slug>`).
- Open: does Herdr show the checkouts under `directory` without `Open worktree...`? The docs do not say. Not tested. Check: set the value, `reload config`, make a worktree with `git worktree add`, and look at the sidebar.
