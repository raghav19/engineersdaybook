# Handoff: design review in the Herdr terminal (2026-12-01)

A record of one session. It can be out of date. Check each path and pane before you rely on it.

## Goal of the owner

Review a PR in the terminal inside the agent sandbox: the text diff, PNG files and Mermaid flowcharts. The owner wants few panes. The owner prefers Plannotator inside the sandbox, and accepts the RAM cost of a browser. The owner will not accept a published port, because it breaks the security model of the sandbox.

## Where the work stands

| Item | State |
|---|---|
| Research note on the plugins | Written. Unpushed. No PR. |
| Plannotator and `terminal-browser` demo | Not started. It needs an image build. |
| `chafa` in the image | One commit. Unpushed. Probably not needed now. |
| Merge of `main` into the note branch | Resolved. The owner has not approved it. |

### Worktrees (both unpushed, no PR)

Both branches exist only in the clone of the sandbox. Push them, or save them as a patch, before you recreate the sandbox. This handoff points at them.

- `/home/agent/.herdr/worktrees/engineersdaybook/docs-terminal-review-tools`, branch `docs-terminal-review-tools`.
  - Commit `77f3b2c` adds `docs/research/terminal-design-review.md`, its index line, a `Related:` line in `terminal-mermaid-rendering.md` and a log entry. The note holds the findings for `reviewr`, `herdr-visuals`, `herdr-mermaid-lite`, `herdr-plugin-mermaid-preview`, `maidog` and `chafa`. Read it first. This handoff does not copy it.
  - Merge commit `75cac36` merges `origin/main`. `docs/research/log.md` conflicted, because both sides appended entries. I kept all entries, with the `main` entries first. The merge review file is `/tmp/merge-review.diff`. `docs/agents/pull-requests.md` step 4 needs the owner to approve it before step 5 and the push.
  - Step 5 passed: the `reviewr` pane showed `1 Changes`, `[branch] vs main`, 4 files and +84 lines.
  - The note does not yet hold the Plannotator and `terminal-browser` findings below. Add them before the push, or write a second note.
- `/home/agent/.herdr/worktrees/engineersdaybook/sandbox-chafa`, branch `sandbox-chafa`.
  - Commit `66ffe3d` adds `chafa` to the `apt-get install` line of `.devcontainer/agent/Dockerfile`, in the final stage. Merge commit `e93dc80` merges `main`.
  - It needs an image rebuild on the host. The owner asked to park it. Do not push it unless the owner asks.

Panes `w1R:p4` (`reviewr`) and `w1R:p5` (the `herdr-mermaid-lite` viewer) were open. They may be gone.

## Findings that the note does not hold yet

Plannotator (`backnotprop/plannotator`, `plannotator/plannotator-tui`, `plannotator/herdr-plannotator`). Source: the READMEs and a code search on 2026-12-01.

- The Plannotator web UI draws Mermaid. Its code has `packages/ui/components/MermaidBlock.tsx` and a Mermaid runtime.
- Remote mode (`PLANNOTATOR_REMOTE=1`, `PLANNOTATOR_PORT`) listens on all interfaces with no login. It needs a published port. The owner rejected that.
- `.devcontainer/compose.yaml` has `internal: true` and `inhibit_ipv4` on the `sandbox` network, and no `ports:` line. Docker normally does not publish ports from an internal network. I did not test it.
- `herdr-plannotator` needs `ogulcancelik/herdr-browser`. The author no longer maintains that plugin. Its README names `zenbu-labs/terminal-browser` as the successor.
- `plannotator-tui` is a static Rust binary. It annotates Markdown and diffs, and sends numbered feedback to the agent. I found no Mermaid drawing in its README.
- Settings that stop outside traffic: `PLANNOTATOR_SHARE=disabled`, `PLANNOTATOR_AI=disabled`, `PLANNOTATOR_JINA=0`. `PLANNOTATOR_BROWSER` sets a custom browser command. I have not tested it with `terminal-browser`.
- The install script `https://plannotator.ai/install.sh` needs a host that is probably not on the allow-list. The binary itself comes from GitHub Releases, which the proxy allows. The sandbox has no `gh`, so the attestation check does not run.

`terminal-browser` (`zenbu-labs/terminal-browser`, commit `b8f7664cd2022824381646947bd165cc65b4eb4d`).

- Electron with Chromium. It sends frames to the pane as Kitty graphics. Its install script warns about the libraries `libnss3 libgtk-3-0 libasound2t64 libgbm1`. The Debian trixie package names are not checked.
- The install is `curl https://terminal-browser.sh/install | bash`. A Cloudflare worker renders the script. The tarball URL and SHA-256 are inside the rendered script. The repo does not show them.
- It has a Herdr plugin (`herdr-plugin`, action `open-split`) and built-in Herdr support.
- It sends usage events and crash reports. `TERMINAL_BROWSER_NO_TELEMETRY=1` turns that off.
- Unknown: the Chromium sandbox in gVisor with `cap_drop: [ALL]`, the size of `/dev/shm`, and rendering without a GPU.
- Nothing documents `terminal-browser` with Plannotator.

## Decisions of the owner

- No published port and no new inbound path.
- Fewer panes is better.
- The owner accepts the RAM cost of a browser.
- Try `terminal-browser` with Plannotator as a demo, then open a fresh PR for it in the sandbox image.

## Next steps, in order

1. The owner runs this on the host and pastes the output. It prints text and runs nothing:
   `curl -fsSL https://terminal-browser.sh/install | grep -E 'VERSION=|CHANNEL=|linux-x64'`
   Use it to pin the version and SHA-256, and to name the download host for `.devcontainer/policy/builder.yaml`. Tools download at image build time, so `agent.yaml` needs no change.
2. Open a fresh worktree from `main`: `herdr worktree create --branch sandbox-plannotator --label plannotator`.
3. Edit `.devcontainer/agent/Dockerfile`: the apt libraries, the pinned `terminal-browser` tarball and the pinned `plannotator` binary from GitHub Releases. Edit `configs/managed-settings.json` and `.devcontainer/README.md` for the Plannotator Claude Code plugin. Read `.devcontainer/AGENTS.md`: a plugin change edits three files in one commit, and the pin must be the full commit SHA. `allowManagedHooksOnly` is on.
4. Set the settings in the environment: `PLANNOTATOR_SHARE=disabled`, `PLANNOTATOR_AI=disabled`, `PLANNOTATOR_JINA=0`, `TERMINAL_BROWSER_NO_TELEMETRY=1`. Try `PLANNOTATOR_BROWSER` with a `terminal-browser open` command.
5. The owner builds the image without a push. Run only the `devcontainer build` part of the section "Update the agent image" in `.devcontainer/README.md`. Then the owner restarts the sandbox and runs the demo.
6. If it works, push and open the PR with the evidence from the run.
7. Approve or redo the merge resolution of `docs-terminal-review-tools`. Add the findings above. Then push and open that PR.

## Risks

- Each failure in the demo costs one image rebuild. The likely failures are the Chromium sandbox, `/dev/shm`, software rendering and a wrong Debian package name.
- The memory limit killed the agent container before (`docs/research/agent-sandbox-memory-footprint.md`). The limit is now 4 GB. Measure a browser pane before you commit to it.
- `mmdr` (the `herdr-mermaid-lite` renderer) is not Mermaid.js. We rendered only four diagrams.
- Do not run `herdr-visuals`. It needs Chromium and 24 system libraries, and it reads the whole session transcript.

## Leftovers to clean up

- Host: two proxy edits in `.devcontainer/policy/agent.yaml`: the host `cdn.playwright.dev`, and the `chrome-for-testing-public` path rule on `storage.googleapis.com`. They are local and uncommitted. Remove them, then run `just proxy-reload`.
- Sandbox, owner approval needed to remove:
  - `~/.cache/ms-playwright-trial` (397 MB).
  - `~/.cache/ml-trial` (a clone of `herdr-mermaid-lite`, the `mmdr` binary and test PNGs). Keep it if you want to preview Mermaid files in a pane.
  - `/tmp/claude-1000/-home-agent-engineersdaybook/0b38e2b1-0467-4b5d-aefb-ba23fa44ba79/scratchpad/` with `hv/`, `hv-test/` and `kitty-show/kitty_show.py`.

## Bug found in the repo (not fixed)

`docs/agents/pull-requests.md` step 5 uses `--entrypoint sidebar`. The installed `reviewr` v0.52.2 names its pane entrypoint `pane`. The step fails with `plugin pane entrypoint 'sidebar' not found`. `--entrypoint pane` works. Fix it in a separate PR. Invoke `writing-for-agents` first.

## Facts for the next agent

- The terminal is Ghostty on the host with Herdr in the sandbox. The owner saw a Kitty graphics PNG in a Herdr pane on 2026-12-01.
- The sandbox cannot install system packages at runtime. It has no root, no compiler and no `apt` lists. `/tmp` is a 512 MB `noexec` tmpfs, so run trials from `~/.cache`.
- A blocked host gives `403`. Do not work around it. Follow `docs/agents/sandbox-network.md`: name each host with a reason, and ask the owner to approve the whole set.
- Do not ask the owner to run a host command that depends on unpushed work. Follow `docs/agents/host-handoff.md`.
- Never print a secret. Never push to `main`.

## Suggested skills

Call the Skill tool for these:

- `asd-ste100`: on all text before you finish (`AGENTS.md` requires it).
- `pr`: when you write a PR body.
- `research`: when you add the Plannotator findings as a note.
- `writing-for-agents`: before you edit `docs/agents/pull-requests.md` or `AGENTS.md`.
- `diagnosing-bugs`: if the demo image fails to start or `terminal-browser` does not draw.
- `grilling`: to stress-test the choice between `terminal-browser` and `plannotator-tui` before you build.
