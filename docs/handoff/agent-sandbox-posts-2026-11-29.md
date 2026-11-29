# Handoff: the Medium and LinkedIn posts on the agent sandbox

Written on 2026-11-29. The index of all handoff documents is `docs/handoff.md`.
Read first: `AGENTS.md`, `.devcontainer/README.md`, `docs/agents/pull-requests.md`.

## Goal

The owner wants a Medium post and a LinkedIn post on the custom agent sandbox in `.devcontainer/`. The posts explain why such a sandbox matters. They focus on the vulnerabilities and on the model behind the design: the six foundations of an agent sandbox.

## State of the work

- [PR #428](https://github.com/raghav19/engineersdaybook/pull/428) is open and not merged. Branch `docs/sandbox-posts`, commit `8ce55c3`. It has both rewritten posts and removes the stale combined diagram. The PR body has the claim-to-source table and the checks that ran.
- The posts are in `.devcontainer/docs/medium-post.md` and `.devcontainer/docs/linkedin-post.md`. Each file ends with the upload order of the images and the alt text.
- Nobody has published either post. The owner does the publish step on Medium and LinkedIn.

## Decisions of the owner

Do not offer the other options again without a new reason.

| Topic | Choice |
|---|---|
| Old drafts | Rework them in place. Do not start a new post in `blog/`. |
| Voice | Simplified Technical English, as in the drafts. Not the casual voice of `blog/spec-driven-workflow/post.md`. |
| Other products | Name none. The focus is the model behind the sandbox. The "why I built my own" section lists five properties and makes no claim about another product. |

## Facts that a fresh session needs

- The old drafts described the Podman and Quadlet design. ADR `.devcontainer/docs/adr/0002-compose-over-quadlet.md` replaced it. The posts now describe Docker Compose, gVisor, two internal networks and two iron-proxy containers.
- Each claim in the posts comes from `.devcontainer/compose.yaml`, `.devcontainer/policy/agent.yaml`, `.devcontainer/policy/builder.yaml` or the README. Check against those files again before you change a claim.
- The incident facts and their sources are in `docs/research/agent-sandbox-incidents.md`.
- The five properties come from earlier trials of other sandboxes. The evidence is in the git tag `docker-sbx` (`code/agent-sandbox/README.md`) and in `docs/research/microsandbox-credential-injection.md`. The posts use the properties only, not the evidence.
- The allowlist in `policy/agent.yaml` has about 60 hosts. The post does not call it short.

## What is left

1. The owner reviews and merges PR #428.
2. The owner opens these links on the host and checks them. The sandbox proxy blocks them, so no session could check them: `invariantlabs.ai`, `cisa.gov`, `stepsecurity.io`, `simonwillison.net`, `nist.gov`, `genai.owasp.org`, `docs.github.com`, `developers.openai.com` and `anthropic.com`.
3. The owner publishes the Medium post, then the LinkedIn post. On LinkedIn, put the repo link in the first comment.

## Open points (ask the owner)

1. `diagrams/concepts.png` says "No network device" in its network gate box. The sandbox uses an internal network with no route out. The Medium post explains the difference in one paragraph. Decide whether to edit the diagram. If yes, follow `docs/agents/diagrams.md`: change the `.drawio`, the `.svg` and the `.png`.
2. `.devcontainer/README.md` says a gVisor bug gives "your host user". Under rootful Docker, an escape can give more. The Medium post says "access to your host". Decide whether to change the README.
3. `policy/agent.yaml` lists `*.substack.com` with no method rule. A write to any Substack host passes the proxy. Decide whether to restrict it.
4. `docs/research/agent-sandbox-incidents.md` points to the old path `.sandbox/agent/proxy/iron-proxy.yaml`.

## Rules and traps

- The `AGENTS.md` rules apply. Use a Herdr worktree. Never push to `main`. Read `docs/agents/pull-requests.md` before a commit or a PR. Write all text in Simplified Technical English.
- Run the linter with `python3 -I .claude/skills/asd-ste100/scripts/ste-lint.py <file>`. The Medium post shows 2 advisory passive-voice findings. Both are the phrase "is read-only", so ignore them.
- A PR body embeds an image only as an SVG with an absolute URL. Never embed a `.png`.
- The plan file of the session is in `~/.claude/plans/` and is temporary. The PR holds the final structure of the posts.

## Suggested skills

- `asd-ste100`: before you finish any change to the posts or the docs.
- `pr`: when you write a PR body.
