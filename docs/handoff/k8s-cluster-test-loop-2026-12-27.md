# Handoff: test each Kubernetes change on a local cluster before the pull request

Written on 2026-12-27 at 09:20 UTC. Each claim was true at that time. Before you act, check the branches, the PRs and the issues again.

Tracking issue: #724. Research: [`flate-offline-flux-check.md`](../research/flate-offline-flux-check.md) and [`kubernetes-manifest-harness.md`](../research/kubernetes-manifest-harness.md).

## Goal of the next session

Build the Kubernetes harness as a validation loop. The agent writes the manifests, proves them on a local cluster, and only then opens the PR. CI runs the same checks again.

## Decisions of the owner

- **The agent writes the code directly.** The owner reviews it in the PR, after the local checks pass. Kubernetes gets no approved `spec.yaml` before the code.
- **The local cluster starts from `main`.** The test deploys what `main` has, when it has something, and then the change on top.
- **The local run and the remote run are the same.** The local checks run from `prek.toml` where possible, and CI repeats them.
- The checks include `flux-schema validate`, `flate` and the rendered manifests.

## The proposed loop

The owner saw this design but did not approve each detail. The parts marked "proposal" need a yes.

1. **Each commit, in prek, a few seconds.** `flate test all`, then `flux-schema` and trivy on the rendered output.
2. **Before the PR, some minutes (proposal).** One recipe, `just cluster-test`:
   1. Point Flux at `main`. Poll until each Kustomization and HelmRelease is Ready.
   2. Point Flux at the pushed branch. Poll again. This tests the upgrade.
   3. Run the live tests of each app.
3. **PR.** The body has the output of `flate diff all --base main` and the result of the live tests.
4. **CI.** The same checks, and the same recipe on a new cluster.

Two more proposals:

- **A gate on the PR, not on the commit.** The agent commits at the end of each turn, so a cluster run on each commit is too slow. A `PreToolUse` hook on `mcp__github__create_pull_request` can stop the PR until the recipe passes on that commit. It needs no `pre-push` hook, which the owner rejected on 2026-12-12.
- **Live tests for each app.** Flux can stay Ready while an app is broken. The first two tests: `curl` through the gateway, and `kubectl auth can-i get secrets` as the ServiceAccount of the MCP server, which must say `no`.

`clusters/k3s/justfile` of `agent-ops` has a start: `up ref=<git ref>` sets the ref of the FluxInstance. It runs only on the host today.

## What the spikes showed

The research note has the tables. In short:

- `flate test all` on `agent-ops` passed in 2.0 s. It failed on a wrong Flux path and on a wrong chart value.
- A route to a wrong service, and an MCP server that can write and read secrets, pass all offline checks. `flate diff` shows both.
- trivy has 205 findings on the full render. The hook of today scans only the files in Git, so it does not show them.

## Problems to settle first

1. **The k3d cluster of #835 cannot run all of `agent-ops`.** #835 is open.
   - It has no storage class. The Postgres cluster `agent-ops-db` asks for a 1Gi volume.
   - Its Pod Security level is `baseline`. The node exporter uses `hostNetwork`, `hostPID` and `hostPath`, so the API server refuses its pods.
   - Choices: an overlay for the local cluster without these two parts, or a change of #835. Do not weaken the guardrails of ADR 0011 without the owner.
2. **`kubectl wait`, `rollout status`, `logs -f` and `get -w` can hang through the proxy** (`networking.md` in #835). The recipe must poll with `kubectl get`.
3. **`flate test` stops the demo of `agent-ops`.** Scenario 1 needs the cert-manager bump to pass CI, and `flate test` fails it. Ask the owner: leave cert-manager out of the check, or start with `gpu-inference`.
4. **trivy on the render needs a rule.** Ask the owner: scan only our own objects, or accept the findings of each upstream chart in `.trivyignore.yaml`.

## What changes in #724

The body of #724 has the design of 2026-12-16. Update it after the owner approves the loop:

- "The agent never writes to the cluster" does not hold for the local test cluster.
- `flate diff` can replace the committed `rendered.yaml` when Flux applies a HelmRelease. #724 has no HelmRelease, so ask the owner which one stays.
- PR 4 of the list has the `prek.toml` of the add-on and its code. The CI step "check changes in their own pull request" fails such a PR. Put `prek.toml` in an earlier PR.

## Related work that did not start

The delivery flow needs one chain from idea to merged code. A draft plan exists only on the host of the owner. Its main points:

- The flow has two chains today: `docs/agents/delivery-flow.md`, and the skills `to-spec`, `to-tickets` and `implement-spec`.
- The proposed stages are Idea, Design, Contract, Slice, Build and Close.
- For Kubernetes, the contract is now the live tests and the offline checks, not a spec.

One gap in the checks of today: `just check` of `agent-ops` is in `code/agent-ops/justfile`. That file is not in the check list of `checks.yaml`, so one PR can change the check and the code.

## Next steps

1. Settle problems 1 and 3 with the owner. → done: the owner names the first project and the overlay or the change of #835.
2. Write the new design and the PR list into #724. → done: the owner approves the issue.
3. Add the offline hooks: `flate` in the `install_args` of `checks.yaml`, then the prek hook. The sandbox image has `flate`. → done: the hook fails on a wrong Flux path.
4. Write `just cluster-test` and the first two live tests. → done: a route to a wrong port fails the recipe.
5. Add the CI job and the gate on the PR. → done: a PR with no passed run does not open.

## Not checked

- No part of the loop ran on a cluster.
- `flate` did not run in the agent sandbox. The proxy must allow each chart host.
- The time of one `cluster-test` run.

## Suggested skills

- `grilling`: for problems 1, 3 and 4.
- `gitops-knowledge`: for the Flux objects and the health checks.
- `pr`: for each PR body.
- `asd-ste100`: on all the text that you write.
