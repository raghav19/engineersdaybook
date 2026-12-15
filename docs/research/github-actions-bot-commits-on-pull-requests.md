# A workflow that commits to its own pull request: approval prompts, the paths filter, signed commits and workflow folders

Question: The workflow `gpu-inference/tools-publisher` builds the tool images on a pull request and commits the new digest pins back to the pull request branch. Why did each bot commit start a new run, and why does GitHub ask for approval of that run? How do you remove the prompt? How can the commit be signed with no third-party action? Can workflow files go in subfolders of `.github/workflows/`?
Source: `github/docs` at `e101f4f9e34b`: `content/actions/reference/workflows-and-actions/events-that-trigger-workflows.md`, `content/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow.md`, `content/actions/how-tos/reuse-automations/reuse-workflows.md`. `actions/checkout` `README.md` at `3d3c42e5aac5` (v7.0.1). `actions/create-github-app-token` `action.yml` at `f418cff399f7` (v3.4.0). `stefanzweifel/git-auto-commit-action` `action.yml` at `d0b01107b5db` (v7.2.1). The GitHub Advisory Database, through the GitHub MCP tool `check_dependency_vulnerabilities`. Runs of PR #630 of this repo. All on 2026-12-11.
Related: [agent-github-app-identity](agent-github-app-identity.md): a second GitHub App, for the sandbox agent. Its bot opens the agent PRs, so the owner can approve them.
Related: [github-merge-union-driver](github-merge-union-driver.md): a workflow that merges `main` into a PR branch, to remove a conflict that GitHub cannot merge on its server, pushes such a bot commit.

Evidence tags: [doc] a docs file that I read from its source repo. [src] a repo file that I read. [measured] an event that I saw in this repo. [inference] my conclusion from the facts above it.

## Answer

1. A `pull_request` event from a commit that a workflow made with `GITHUB_TOKEN` creates a run that waits for approval. A user with write access approves it on the pull request page. [doc]
2. A GitHub App installation token or a personal access token in place of `GITHUB_TOKEN` removes the prompt. The run then starts automatically. [doc]
3. The `paths` filter of the `pull_request` runs in PR #630 matched bot commits that changed only `code/gpu-inference/justfile`, which is not in the filter. So the filter saw the full diff of the pull request, not only the last commit. [measured] [inference]
4. Points 1 and 3 together make a loop: each approved run builds, pins and commits, and the commit makes the next run. A job condition on `github.actor` breaks the loop. [measured]
5. GitHub does not support subfolders of `.github/workflows/`. Group workflows by the file name. [doc]

## 1. Runs from a commit with `GITHUB_TOKEN`

| Fact | Evidence |
|---|---|
| "When a pull request is created or updated by a workflow using `GITHUB_TOKEN`, `pull_request` events with the `opened`, `synchronize`, or `reopened` activity types create workflow runs that require approval. A user with write access to the repository can approve these runs from the pull request page." | [doc] `events-that-trigger-workflows.md`, notes of `pull_request` |
| "With the exception of `workflow_dispatch` and `repository_dispatch`, other `GITHUB_TOKEN`-triggered events do not create workflow runs at all." | [doc] same note |
| A GitHub App installation token or a personal access token "also lets `pull_request` workflows run automatically (without the approval prompt described above) when the pull request is created or updated by automation." | [doc] `trigger-a-workflow.md` |
| In PR #630, the pin commits `87eccf1`, `28b93fd` and `44170b4` came from the contents API with `GITHUB_TOKEN`. Each one led to a new run. The owner saw an approval prompt for these runs. | [measured] |

- So the older rule "events triggered by the `GITHUB_TOKEN` will not create a new workflow run" is no longer complete for `pull_request` events. GitHub creates the run, and the run waits for approval. [doc] [inference]

## 2. The `paths` filter on a pull request

- The workflow has `paths: [code/gpu-inference/tools/**, .github/workflows/gpu-inference-tools-publisher.yaml]`. The bot commits changed only `code/gpu-inference/justfile`. Runs still started for them. The pull request as a whole changes `tools/**`. [measured]
- So a `paths` filter does not stop a run for a commit that changes other files, when the pull request already matches. Do not use the filter to prevent a loop. [inference]

## 3. Stop the loop and remove the prompt

| Option | Prompt | Loop | Evidence |
|---|---|---|---|
| Job `if: github.actor != 'github-actions[bot]'` | Stays. The skipped run still waits for approval. | Stops. An approved run skips its jobs. | [measured] PR #630, commit `3a486bc`: the branch stayed still after the next pin. |
| Commit with a GitHub App token, and `if: github.actor != '<app-slug>[bot]'` | Gone. The run starts and skips. | Stops. | [doc] `trigger-a-workflow.md`. [measured] PR #630, commits `4c2a4e8`, `25f00e7` and `8e7eb33`: author `mcp-gh-local[bot]`, committer GitHub. The owner saw each run start with no prompt and skip its jobs. |

- `actions/create-github-app-token` v3.4.0 (2026-11-18) takes `client-id` (the action marks the input `app-id` as deprecated), `private-key`, `owner`, `repositories` and one `permission-<name>` input for each permission, for example `permission-contents: write`. Its outputs are `token`, `installation-id` and `app-slug`. By default it revokes the token when the job ends (`skip-token-revoke: false`). [src] `action.yml`
- The GitHub Advisory Database had no advisory for `actions/create-github-app-token` 3.4.0, `stefanzweifel/git-auto-commit-action` 7.2.1, `actions/checkout` 7.0.1, `actions/upload-artifact` 7.0.2 or `actions/download-artifact` 8.0.2. [measured] on 2026-12-11

## 4. Commit from a workflow

| Way | Third-party code | Signed | Evidence |
|---|---|---|---|
| `git commit` and `git push` in a `run` step | None | No | [doc] `actions/checkout` README, "Push a commit to a PR using the built-in token". It needs `ref: ${{ github.head_ref }}`, because a `pull_request` run checks out a detached merge commit. |
| `stefanzweifel/git-auto-commit-action` | Yes | No | [src] `action.yml`: `file_pattern`, default user `github-actions[bot]`, default author `${{ github.actor }}`, output `changes_detected`. |
| `gh api --method PUT repos/<owner>/<repo>/contents/<path>` | None. `gh` is on the GitHub runners. | Yes. The committer is GitHub (`web-flow`). | [measured] commit `87eccf1`: author `github-actions[bot]`, committer `GitHub`. The `sha` field is the blob of the old file. |

- The bot email `41898282+github-actions[bot]@users.noreply.github.com` has the form `{user.id}+{user.login}@users.noreply.github.com`. `41898282` is the user ID of `github-actions[bot]`. [doc] `actions/checkout` README
- Not checked: the "Verified" label of commit `87eccf1`. The MCP tool did not return the verification field.

## 5. Workflow files and folders

- "As with other workflow files, you locate reusable workflows in the `.github/workflows` directory of a repository. Subdirectories of the `workflows` directory are not supported." [doc] `reuse-workflows.md`
- So the grouping comes from the file name. This repo uses `<project>-<purpose>.yaml` with `name: <project>/<purpose>`, for example `gpu-inference-tools-publisher.yaml` and `gpu-inference/tools-publisher`. [repo] [inference]
- Shared steps can go in a composite action in `.github/actions/<name>/action.yml`, where subfolders work. [inference] Not checked in the docs.

## Not checked

- Whether the commit of `git-auto-commit-action` (`afff983`, a `git push` with `GITHUB_TOKEN`) also made a run that waited for approval.
- A docs statement on how the `paths` filter compares the files of a `pull_request` event. The fact in section 2 is from runs only.
