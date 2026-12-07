# Handoff: Karpenter lessons on k3s with KWOK

Written on 2026-12-07. The index of all handoff documents is `docs/handoff.md`.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, then the project [`README.md`](../../README.md) and [`MISSION.md`](../../MISSION.md).

## Goal

The owner learns Karpenter hands-on for a DevOps and FinOps resume. `MISSION.md` has the goal, the success list and the constraints. The next session has two jobs:

1. Teach. The owner runs the lessons on the host k3s cluster and asks questions through `/teach`.
2. Fix. A lesson that fails on the host gets a fix in this project.

## State of the work

- Branch `feat/karpenter-kwok-labs`, [PR #566](https://github.com/raghav19/engineersdaybook/pull/566), open. The PR body has the evidence and the open checks. Do not copy it here.
- Commits: `ffaeff6` (labs, justfile, docs, research note) and `8e9d33e` (change to the `/teach` format). The rest are merges of `origin/main`.
- Worktree: `~/.herdr/worktrees/engineersdaybook/karpenter-kwok`.
- Research note: [`docs/research/karpenter-kwok-k3s.md`](../../../../docs/research/karpenter-kwok-k3s.md). It has the sources, the measured behavior and the places where the docs and the code differ.
- The owner has not run any lesson. `learning-records/` has only `0001`, the prior knowledge.

## Decisions of the owner

Do not offer the other options again without a new reason.

| Topic | Choice |
|---|---|
| Fake nodes | KWOK, through the official Karpenter KWOK cloud provider |
| Cluster | The host k3s cluster. The owner can repurpose it. |
| Kubernetes version | Keep k3s v1.37.2, although the Karpenter matrix lists up to 1.36. It worked in the tests. |
| Testing | Test every lesson before the owner uses it. The tests ran on a throwaway k3d cluster. The owner chose tests with no install on the host cluster. |
| Format | A `/teach` workspace: HTML lessons with quizzes, reference pages, `MISSION.md`, `RESOURCES.md`, `NOTES.md`, learning records |
| Text | ASD-STE100. `/writing-for-agents` for the README. |
| Scope | All in one PR: labs, lessons, docs, research note and this handoff |

## How to edit the lessons

- `lessons/*.html` is the source of truth. Edit the HTML. A one-off script converted the old markdown guides, and the PR deletes those guides.
- A quiz is `<div class="quiz" data-answer="N">`, with buttons and a hidden `<p class="why">`. `N` is the index of the correct button, from 0. [`assets/quiz.js`](../../assets/quiz.js) reads it.
- Quiz rules from `/teach`: all options of a question have the same word count. The correct position varies (now 28, 25 and 26 at positions 0, 1 and 2). Keep both rules when you add a question.
- Each lesson links [`reference/glossary.html`](../../reference/glossary.html). Use a term only with its glossary meaning. Add new terms there first.
- `labs/<NN>-<name>/` holds the manifests that a lesson applies. A lesson runs its commands from `code/karpenter-kwok`.

## Verified and not verified

Verified: the PR body, section "Evidence".

Not verified:

- No lesson ran on the host cluster. The first host run is the first real test.
- No person or browser looked at the pages. The sandbox has no headless browser.
- The full lab script did not run again after the fix to lesson 09. The agent checked lesson 09 by hand.
- No Mermaid parser ran on `docs/how-karpenter-works.md`.
- Not tested in any lesson: the `Balanced` policy, spot-to-spot consolidation, a Karpenter controller upgrade, CapacityBuffer `percentage`, and `do-not-disrupt` against repair.

## Host steps (the owner does these)

1. Free port 5000 on `127.0.0.1`. `just up` starts the registry `karpenter-lab-registry` there.
2. Run `just up` in `code/karpenter-kwok`. The first run builds the image and needs about 3 minutes.
3. Run `just reset` after each lesson. Run `just down` to remove everything.

## Traps

- The lab check script is not in the repo. It was at `/tmp/claude-1001/s/989086591546/scratchpad/validate.sh`, a scratch folder that a reboot clears. It checked 43 results over all labs.
- k3d needs a trick to pull from `localhost:5000`: a second registry container in the network namespace of the k3d node, on the same volume. Use this for tests only. The host k3s needs no trick.
- `docker inspect karpenter-lab-registry` also matches the volume with the same name. The justfile uses `docker container inspect`.
- A lesson output that looks wrong is often a fact from the research note. Check these first: the 5-minute consolidation recheck, the repair threshold that rounds up, and `just cost`, which shows the list price and not the overlay price.
- The `flux-schema-catalog` MCP server was not available. The CRD fields came from the CRD files of v1.15.2. Check them on that server when it is available (`docs/agents/kubernetes.md`).
- `docs/agents/diagrams.md` asks for a draw.io picture. The docs use Mermaid, because the sandbox has no draw.io export tool.
- The `/teach` and `/handoff` skills allow only the owner to start them. The agent cannot call them, but it can follow their files in `.claude/skills/`.

## Suggested skills

- `teach`: the owner starts it in `code/karpenter-kwok`. Follow `.claude/skills/teach/SKILL.md`. Write a learning record when the owner shows new knowledge.
- `diagnosing-bugs`: when a lesson fails on the host.
- `asd-ste100`: required before you finish a change.
- `writing-for-agents`: before you edit the README.
- `pr`: when you update the PR body.
- `research`: for the gaps in `RESOURCES.md`.
