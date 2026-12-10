# Handoff: GPU inference lab, the design is final, Day 1 in Terraform next

Written on 2026-12-10 at 21:44 UTC. The index of all handoff documents is `docs/handoff.md`.
Each statement was true at that time. The state can be different now. Before you act, check the branch, the PR and the AWS account.
Read first: `AGENTS.md`, `docs/agents/pull-requests.md`, then the project [`README.md`](../../README.md), [`CONTEXT.md`](../../CONTEXT.md), [the design](../design.md) and Day 1 of [the plan](../plan.md).
Earlier handoffs: [`gpu-inference-2026-12-09.md`](gpu-inference-2026-12-09.md) and [`gpu-inference-keda-2026-12-10.md`](gpu-inference-keda-2026-12-10.md). This PR closes most of their open points.

## Goal

The owner learns GPU orchestration and inference optimization by building. The lab serves Qwen3.8-27B-FP8 with vLLM on EKS in 5 days. This session closed the design. The owner said that the design is final. Day 1 (repo shape, `account`, `storage`, `network`, the `up` and `down` workflows) starts on 2026-12-11 in Terraform. Nothing ran on AWS.

## State of the work

- PR #616, branch `gpu-inference/final-design`, head `c530818`. The PR body has the decision table and the evidence. Do not copy them here.
- Worktree: `../engineersdaybook.worktrees/gpu-config-model` (branch `gpu-inference/config-model`, the same commits). The diagram branch `gpu-inference/diagram-review` is merged into the PR.
- The AWS cost is $0.
- Decisions with their reasons: [ADRs 0011 to 0016](../adr/).
  - [ADR 0015](../adr/0015-config-as-flat-data-and-one-folder-for-each-component.md): the `config/` folder, the four Terraform components, the bucket rules, the `up` and `down` chains, the CI role.
  - [ADR 0016](../adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md): the API keys and your IP.
- Diagrams: [`gpu-inference.drawio`](../diagrams/gpu-inference.drawio) has 7 pages. This session changed `architecture` (Redis and the "token counts" arrow) and `gitops-flow`, and added `token-limit`.
- Research notes of this session (in `docs/research/`):
  - [`config-layering-terraform-flux.md`](../../../../docs/research/config-layering-terraform-flux.md)
  - [`gateway-api-keys-and-client-ip-sources.md`](../../../../docs/research/gateway-api-keys-and-client-ip-sources.md)
  - [`envoy-ratelimit-redis-token-limit.md`](../../../../docs/research/envoy-ratelimit-redis-token-limit.md)
- `.devcontainer/policy/agent.yaml`: the owner asked to commit 15 research hosts and a read-only `*.amazonaws.com` rule. The owner asked to delete `b0.p.awsstatic.com`, so it is not in the PR.

## Decisions of the owner

| Topic | Choice |
|---|---|
| Config | One `config/` folder of flat values, global then the region. Part 3 `config-builder` with no code change. One JSON file for Terraform and Kustomize (ADR 0015) |
| Commands | Plain commands only. No regex, no `yq` reduce, no `grep` or `jq` filters. Accept the Terraform warnings for names that a root does not use |
| Component names | The folder name is the component name. Terraform: `account`, `storage`, `network`, `cluster` |
| Buckets | The state bucket is apart from the weights bucket of each region. Both block public access and encrypt at rest. `use_lockfile = true` |
| Setup and teardown | GitHub Actions `up` and `down` chain the components. `down` also runs each night |
| API keys | Secrets Manager and External Secrets Operator. Rate limits and token limits count per API key (ADR 0016) |
| Your IP | Only in a Terraform security group. CI reads it from the GitHub secret `CLIENT_IP` |
| User sign-in | Later, a JWT from Amazon Cognito (plan, open question 10) |
| `gitops-flow` page | GitHub and Flux in place of "You". A short `dependsOn` row and a short AMI row |

## Open questions for the owner

These are in [the plan](../plan.md#open-questions) or below. Decide each one before its day.

1. Rendered charts or a HelmRelease (plan, question 11). Before Day 3.
2. The TLS certificate (plan, question 8). Before Day 3.
3. The token limit fails open when Redis is down. Keep that, or set `failClosed`? Before Day 3.
4. The flow logs: optional or required (plan, question 6). Before Day 1, step 8.
5. Day 1, step 11 deletes the test instance, but Day 2 uses it as the access node. Which one is correct? Before Day 1, step 11.

## Next steps

1. The owner merges PR #616. → check: the PR is merged.
2. The owner runs `just proxy-reload` on the host. → check: `curl -sI https://karpenter.sh` from the sandbox gives no `403`.
3. Day 1 of [the plan](../plan.md), from step 0. Start a new branch from `main`. → check: the proof of step 9 and the destroy of step 11.
4. A separate PR after the merge: the flows page. See the next section.

## Follow-up PR: the flows page

The owner asked for this after the design was final, as its own PR after PR #616 merges.

- Add the model streamer flow. It is weight path (A) in [the concepts doc](../concepts.md#two-weight-paths): vLLM streams the safetensors files from S3, through the S3 gateway endpoint, to the GPU, with `--load-format runai_streamer`. No page shows this flow now.
- Put four flows together on one draw.io page: the request flow, KEDA scaling, the token limit with Redis, and the model streamer.
- The owner also said: "represent that separately in the design as per context". Two readings. Ask the owner to choose:
  - (a) The design doc gets its own section for the model streamer flow, the same as the other "Each request" sections.
  - (b) The flows stay as separate pages too, and the combined page is an extra overview.

## Not verified

- The Mermaid blocks. The sandbox has no Mermaid parser.
- `config-builder` and `terraform -var-file` ran on a scratch layout only, not on the real `config/` folder.
- The NLB security group by its `Name` tag, and ESO with Pod Identity, on a real cluster.
- A GitHub runner that reaches the private EKS API through the Session Manager tunnel.
- Envoy AI Gateway sets the ext_proc timeout of the picker call to 300 s. The cold start budget is 900 s.
- The picker chart requests 8 CPU and 8 GiB. The system node is a t4g.large.

## Traps

- `account` makes the state bucket, so it starts with a local state. Run `terraform init -migrate-state` after the first apply.
- Put a version such as `1.10` in quotes in `config/`, or YAML reads it as the number `1.1`.
- Each Terraform input name is in `variables.tf` and in `setters.yaml`. `config-builder` stops on a name that no `setters.yaml` lists.
- Never put your IP or an API key in `config/`, in a workflow input or in a log. The repo is public.
- The architecture and `gitops-flow` pages do not show ESO and Secrets Manager yet. `days.drawio` still has the plain rate limit box.

## Sandbox traps

- Run git with `GIT_CONFIG_GLOBAL=/dev/null`. The sandbox has no `gh`. Use the GitHub MCP tools.
- On a `403` for a public host, stop and ask the owner. Read [`docs/agents/sandbox-network.md`](../../../../docs/agents/sandbox-network.md).

## Suggested skills

- `aws-networking`, `aws-iam` and `aws-storage`: for the VPC, the CI role trust policy and the bucket policies.
- `tdd`: start each component from a check that fails.
- `domain-modeling`: if a decision changes an ADR.
- `pr`: for the PR body.
- `asd-ste100`: required before you finish a change.
