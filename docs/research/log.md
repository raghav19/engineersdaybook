# Research log

Append-only. One entry for each ingest or lint run. Use the heading form `## [YYYY-MM-DD] ingest|lint | <title>`. Find entries with `grep '^## \[' docs/research/log.md`.

## [2026-11-29] ingest | LLM wikis: Karpathy's LLM Wiki and OpenWiki

- Added `llm-wiki-openwiki.md`.
- Created `index.md` with one line for each of the 26 earlier notes.
- Added `docs/agents/research-wiki.md` for the operations ingest and lint, and a pointer in `AGENTS.md` section 17.

## [2026-11-29] lint | 17 findings, 8 corrected

- Ran the lint over the 26 earlier notes. The checks for broken links and orphans found nothing.
- Corrected a stale `AGENTS.md` section number and the `ty` pin location in `python-conventions.md`, and a wrong claim in `kubernetes-agent-sandbox.md`.
- Added `Related:` lines to `manifest-diff-ci.md`, `mcp-client-workload-identity.md`, `vm-editor-ttt.md`, `vm-editor-options.md` and `agent-sandbox-devcontainer-spike.md`.
- Corrected two lines of `index.md` that repeated replaced verdicts.
- We left these as dated records: cited files that moved or no longer exist (`.sandbox/`, `.msb/`, `.sbx/`, `clusters/kind/`). Four handoff files that `remote-buildkit-for-agent-sandbox.md` cites were never committed.
- Dropped one finding: `agent-substrate.md` gives the tag date of `v1.0.12`, and two other notes give the release date.

## [2026-11-29] ingest | Four notes that arrived from main

- Added index lines for `agent-sandbox-egress-survey.md`, `agent-sandbox-memory-footprint.md`, `agent-sandbox-read-egress-scope.md` and `terminal-mermaid-rendering.md`. They reached `main` while the research wiki was in review.
- Did not compare them with the older notes. We added no `Related:` line for them yet.

## [2026-11-29] ingest | What the comments on Karpathy's LLM Wiki gist report

- Added `llm-wiki-gist-comments.md` and its index line.
- Added a `Related:` line to `llm-wiki-openwiki.md`.
- Changed `docs/agents/research-wiki.md`: a body-search sentence, a missing-citation defect, quoted findings, and the commands 10 and 11.
- Found 9 notes with no `Source:` line. The guide now uses the `Question:` line for them. The headers are not changed.

## [2026-12-01] ingest | What the triggers of agent-ops send

- Added `agent-ops-trigger-contracts.md` and its index line.
- Found no related note. The notes on a Flux `Receiver` and on a read-only kubeconfig do not share a claim with it. No `Related:` line changed.

## [2026-12-01] ingest | Bookinfo and Boutique facts in the agent-ops note

- Changed `agent-ops-trigger-contracts.md`: two findings on the manifests, and the Istio gap became a Traefik gap.
- Changed the index line of the note.
- Found no related note. No `Related:` line changed.

## [2026-12-01] ingest | The note that ADR 0001 of agent-ops cites

- Added `agentic-aiops-k3s.md` and its index line. A new index section, Agent ops, holds it.
- Added a `Related:` line to `agent-substrate.md`. Both notes say that kagent 1.x runs on Substrate.

## [2026-12-04] ingest | MicroVM or gVisor for the agent sandbox

- Added `microvm-vs-gvisor-agent-sandbox.md` and its index line.
- Added a `Related:` line to `podman-sandbox-runtimes.md`, `agent-substrate.md`, `agent-benchmark-low-memory.md`, `agent-sandbox-build-capability.md`, `microvm-workload-attestation-spire.md` and `agent-sandbox-devcontainer-spike.md`.
- Found no contradiction. One correction of scope: the `kvm` platform and `/dev/kvm` of `podman-sandbox-runtimes.md` are true for the Arch host only, not for the Debian VM.

## [2026-12-06] ingest | prmt and skim in place of starship and fzf

- Added `agent-sandbox-prompt-and-finder.md` and its index line.
- Added a `Related:` line to `agent-sandbox-memory-footprint.md`. Its line about `starship init` and `fzf --bash` is out of date.

## [2026-12-07] ingest | skim draws at full height

- Added one finding to `agent-sandbox-prompt-and-finder.md`: the skim bindings start `sk` at full height, the fzf bindings used `--height 40%`.

## [2026-12-07] ingest | Process sandbox for Claude in place of gVisor

- Added `agent-sandbox-claude-process-sandbox.md` and its index line.
- Added a `Related:` line to `microvm-vs-gvisor-agent-sandbox.md`.

## [2026-12-07] ingest | nono as the process sandbox for Claude

- Added `agent-sandbox-nono-for-claude.md` and its index line.
- Added a `Related:` line to `agent-sandbox-claude-process-sandbox.md`.

## [2026-12-07] update | nono end-to-end test

- Added the end-to-end results to `agent-sandbox-nono-for-claude.md`: start times, `nono wrap`, Herdr detection.

## [2026-12-07] ingest | skim panel height against fzf

- Changed the height finding in `agent-sandbox-prompt-and-finder.md`: added the minimum height and the difference in result order.

## [2026-12-07] ingest | Herdr with agents in nono

- Added `herdr-with-nono.md` and its index line.
- Added a `Related:` line to `agent-sandbox-nono-for-claude.md`.

## [2026-12-07] ingest | nono enforcement and network

- Added `nono-enforcement-and-network.md` and its index line.
- Added the test results to `herdr-with-nono.md`.

## [2026-12-07] ingest | one container instead of agent and iron-proxy

- Added `agent-sandbox-single-container.md` and its index line.
- Corrected the one-container column of its table before the first commit.
- Added a `Related:` line to three agent sandbox notes.

## [2026-12-07] ingest | start time of Claude Code in nono

- Added `agent-sandbox-startup-time.md` and its index line.
- Added a `Related:` line to `agent-sandbox-nono-for-claude.md`.

## [2026-12-07] ingest | one container with firewall rules by user

- Added the test results to `agent-sandbox-single-container.md`.

## [2026-12-07] ingest | Karpenter with the KWOK provider on k3s

- Added `karpenter-kwok-k3s.md` and its index line, in the new section "Kubernetes autoscaling".
- No related note.

## [2026-12-07] ingest | nono TCP port rules in the agent sandbox

- Added `nono-tcp-port-rules.md` and its index line.
- Added a `Related:` line to `nono-enforcement-and-network.md`, `agent-sandbox-nono-for-claude.md` and `agent-sandbox-single-container.md`.

## [2026-12-07] ingest | Cost of shell completion in the agent sandbox

- Added `agent-sandbox-shell-completion-cost.md` and its index line.
- Added a `Related:` line to `agent-sandbox-prompt-and-finder.md`.

## [2026-12-07] ingest | Karpenter on EKS: install, labels, zones and spread domains

- Added `karpenter-eks-design-rules.md` and its index line.
- Added a `Related:` line to `karpenter-kwok-k3s.md`.

## [2026-12-08] ingest | GPU inference stack on EKS: model, vLLM, AWS and long-context facts

- Added `gpu-inference-stack.md`.
- `karpenter-eks-design-rules.md`: added a `Related:` line.
- `index.md`: added the section GPU inference.

## [2026-12-09] ingest | AWS VPC facts for the EKS lab: regional NAT, reserved IPs, S3 gateway endpoint, EKS subnets, managed ACK

- Added `aws-vpc-eks-lab-facts.md`.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added a line in the section GPU inference.

## [2026-12-09] ingest | AWS edge protection for an NLB: Shield Standard, WAF targets, CloudFront VPC origins

- Added `aws-edge-protection-nlb.md`.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added a line in the section GPU inference.

## [2026-12-09] ingest | agentgateway v1.8.1: security policies at L7, and the Service of a Gateway

- Added `agentgateway-security-policies.md`.
- `index.md`: added a line in the section GPU inference.
- `aws-edge-protection-nlb.md`: added a `Related:` line.

## [2026-12-09] update | agentgateway-security-policies: the Coraza connectors

- `agentgateway-security-policies.md`: added the section "The Coraza connectors".

## [2026-12-09] ingest | Envoy AI Gateway v1.3.0 (Agent Router): LLM routing, token limits and a Coraza WAF on Envoy Gateway

- Added `envoy-ai-gateway-inference-and-waf.md`.
- `index.md`: added a line in the section GPU inference.
- `agentgateway-security-policies.md`: added a `Related:` line.

## [2026-12-09] ingest | Guardrails for LLM and MCP traffic at the gateway: upstream Kubernetes APIs and Envoy options

- Added `llm-mcp-guardrails-upstream.md`.
- `index.md`: added a line in the section GPU inference.
- `envoy-ai-gateway-inference-and-waf.md`: added a `Related:` line.
- `gpu-inference-stack.md`: added a `Related:` line.

## [2026-12-09] ingest | Where to put a WAF and DoS protection in Kubernetes (CNCF blog, NGINX, 2022)

- Added `waf-and-dos-placement-in-kubernetes.md`.
- `index.md`: added a line in the section GPU inference.
- `aws-edge-protection-nlb.md`: added a `Related:` line.

## [2026-12-09] ingest | nono deny rules and a buildx builder for the shell

- Added `nono-deny-and-buildx-builder.md` and its index line.
- Added a `Related:` line to `agent-sandbox-nono-for-claude.md` and `remote-buildkit-for-agent-sandbox.md`.

## [2026-12-09] ingest | How the agents are kept from the Docker socket

- Added `nono-docker-socket-block.md` and its index line.
- Added a `Related:` line to `nono-deny-and-buildx-builder.md` and `agent-sandbox-nono-for-claude.md`. Updated the design link in `nono-deny-and-buildx-builder.md`.

## [2026-12-09] ingest | Docker socket block: nono settings only

- `nono-docker-socket-block.md`: the wrapper is now a rejected option. Added nono issue #2080 and PR #2391 as the upstream fix.
- Updated the `Related:` lines in `agent-sandbox-nono-for-claude.md` and `nono-deny-and-buildx-builder.md`, and the index line.

## [2026-12-09] ingest | Host BuildKit socket: proven af_unix race

- `nono-docker-socket-block.md`: retitled for Docker and BuildKit sockets. Upgraded the TOCTOU from theoretical to proven (a live race won ~25%). Added the nono #2080 fix detail (Landlock ABI 9, NEP-0004, outer VM for high risk).
- Updated the `Related:` lines in `nono-deny-and-buildx-builder.md` and the index line, for the host BuildKit design.

## [2026-12-09] ingest | How VS Code finds and shows git worktrees

- Added `vscode-git-worktrees.md`.
- `herdr-with-nono.md`: added a `Related:` line.
- `index.md`: added a line in Tools and conventions.

## [2026-12-09] ingest | agentgateway: authorization by the SPIFFE ID of the caller

- Added `agentgateway-spiffe-authz.md` and its index line.
- `mcp-client-workload-identity.md`: added a `Related:` line.

## [2026-12-09] ingest | Zed and the agent sandbox dev container

- Added `zed-dev-containers.md`.
- `vm-editor-options.md`, `agent-sandbox-memory-footprint.md`: added a `Related:` line.
- `index.md`: added a line in Tools and conventions.
- `zed-dev-containers.md`: added the section "The VS Code look and keys".
- `zed-dev-containers.md`: added the git panel and worktree folder facts.
- `zed-dev-containers.md`: added the project and server settings facts.
- `zed-dev-containers.md`: added the blocker: no dev container on an SSH host in Zed `v1.32.0`.
- `zed-dev-containers.md`: the SSH limit does not block the owner. VS Code and Docker run on one machine.
- `zed-dev-containers.md`: added the settings for the VS Code experience.
- `zed-dev-containers.md`: added the Omazed facts.

## [2026-12-10] ingest | Where each Zed setting takes effect

- `zed-dev-containers.md`: added the section "Where each Zed setting takes effect".
- `zed-dev-containers.md`: corrected the `disable_ai` facts. A trusted project file also sets the global value. Added the facts for `v1.30.2` and the host and container state.
- `zed-dev-containers.md`: recorded that `configs/zed-settings.json` moved to the host settings.

## [2026-12-10] ingest | iron-proxy secret sources and caching

- `iron-proxy-secret-sources.md`: new note.
- `agent-sandbox-single-container.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | jactionlint or actionlint for the workflow hook

- `jactionlint-vs-actionlint.md`: new note.
- `index.md`: added one line.

## [2026-12-10] ingest | VS Code attach checks

- `agent-sandbox-devcontainer-spike.md`: added the section "VS Code attach checks", moved from `.devcontainer/README.md`.

## [2026-12-10] ingest | KEDA for vLLM pods behind an InferencePool

- `keda-llm-inference-autoscaling.md`: new note.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | vLLM prefix caching compared with Anthropic prompt caching

- `vllm-prefix-cache-vs-anthropic-prompt-caching.md`: new note.
- `keda-llm-inference-autoscaling.md`: added the InferencePool v1 fields, the EPP statements of the discussion and a `Related:` target.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | NLB idle timeout, EKS endpoint access and the Prometheus remote-write receiver

- `nlb-idle-timeout-and-eks-endpoint-access.md`: new note.
- `aws-vpc-eks-lab-facts.md`: added a `Related:` line.
- `aws-edge-protection-nlb.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | draw.io export from the command line

- `drawio-cli-export.md`: new note.
- `index.md`: added one line.
- `drawio-cli-export.md`: added the HKUDS skill `cli-anything-drawio` and the skill `shun/drawio-cli`.
- `drawio-cli-export.md`: added the official draw.io plugin for Claude Code.

## [2026-12-10] ingest | EKS private-only endpoint: access from a laptop

- `eks-private-endpoint-laptop-access.md`: new note.
- `nlb-idle-timeout-and-eks-endpoint-access.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | ECR VPC endpoints and the S3 gateway endpoint

- `ecr-vpc-endpoints.md`: new note.
- `aws-vpc-eks-lab-facts.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | Grafana k6 as the load client for LLM streaming

- `k6-llm-load-test.md`: new note.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | EKS node AMI family for the GPU inference lab

- `eks-gpu-ami-family.md`: new note.
- `gpu-inference-stack.md`: added a `Related:` line.
- `karpenter-eks-design-rules.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | A bot that updates the EKS AMI pin of a Karpenter EC2NodeClass

- `eks-ami-pin-bot.md`: new note.
- `karpenter-eks-design-rules.md`: added a `Related:` line.
- `karpenter-kwok-k3s.md`: added a `Related:` line.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] lint | Link the two EKS AMI notes

- `eks-ami-pin-bot.md`: added a `Related:` line.
- `eks-gpu-ami-family.md`: added a `Related:` line.

## [2026-12-10] ingest | How the endpoint picker selects a vLLM pod, and prefix affinity for a chat session

- `epp-pod-selection-and-prefix-affinity.md`: new note.
- `keda-llm-inference-autoscaling.md`: added a `Related:` line.
- `gpu-inference-stack.md`: added a `Related:` line.
- `envoy-ai-gateway-inference-and-waf.md`: added a `Related:` line.
- `vllm-prefix-cache-vs-anthropic-prompt-caching.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | Layers and names for a multi-region configuration of Terraform and Flux

- `config-layering-terraform-flux.md`: new note.
- `flux-app-of-apps-equivalent.md`: added a `Related:` line.
- `rendered-manifest-pattern.md`: added a `Related:` line.
- `ephemeral-env-platform-gaps.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-10] ingest | Where the API keys and the client IP of the GPU lab gateway come from

- Added `gateway-api-keys-and-client-ip-sources.md`.
- Added `Related:` lines to `envoy-ai-gateway-inference-and-waf.md`, `aws-edge-protection-nlb.md` and `config-layering-terraform-flux.md`.
- `index.md`: added one line.

## [2026-12-10] ingest | How Envoy Gateway v1.10.0 and the rate limit service keep a token limit in Redis

- `envoy-ratelimit-redis-token-limit.md`: new note.
- `envoy-ai-gateway-inference-and-waf.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-11] ingest | iron-proxy aws_auth: AWS calls from the sandbox with no AWS key in the sandbox

- `iron-proxy-aws-auth.md`: new note.
- `iron-proxy-secret-sources.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-11] ingest | The AWS MCP Server from the sandbox, through iron-proxy

- `aws-mcp-server-through-iron-proxy.md`: new note.
- `iron-proxy-aws-auth.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-11] ingest | GitHub Actions OIDC and the AWS role trust: the claims that IAM can check

- `github-oidc-aws-trust-claims.md`: new note.
- `eks-ami-pin-bot.md` and `config-layering-terraform-flux.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-11] ingest | Model weights from S3: the Run:ai streamer against the Mountpoint for S3 CSI driver

- `s3-model-loading-runai-vs-mountpoint.md`: new note.
- `gpu-inference-stack.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-11] ingest | AWS cost facts for the GPU lab: us-east-1 prices, cost allocation tags, ECR lifecycle and scanning, `*.api.aws` hosts

- `aws-lab-cost-and-ecr-facts.md`: new note.
- `ecr-vpc-endpoints.md`, `aws-vpc-eks-lab-facts.md`, `gpu-inference-stack.md` and `aws-mcp-server-through-iron-proxy.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-11] ingest | A reviewed Terraform plan as an OCI artifact: plan on the pull request, apply the same plan after the merge

- Added `terraform-saved-plan-oci-artifact.md`.
- Added a `Related:` line to `github-oidc-aws-trust-claims.md`, `aws-vpc-eks-lab-facts.md` and `rendered-manifest-pattern.md`.
- Added one line to `index.md` under "GPU inference".

## [2026-12-11] ingest | A workflow that commits to its own pull request; the owner's decisions on the Terraform plan flow

- Added `github-actions-bot-commits-on-pull-requests.md`.
- Changed `terraform-saved-plan-oci-artifact.md`: `crane` commands, section 6 (decisions of the owner) and section 7 (apply before the merge, and more environments).
- Added a `Related:` line to `eks-ami-pin-bot.md`.
- Changed the line of `terraform-saved-plan-oci-artifact.md` and added one line in `index.md`.

## [2026-12-11] update | github-actions-bot-commits-on-pull-requests: the GitHub App token, measured

The pin job of PR #630 now commits with a GitHub App token. The run of each bot commit started with no approval prompt and skipped its jobs.

## [2026-12-11] ingest | A prek hook that fails on a Mermaid syntax error

- `mermaid-parse-check.md`: new note.
- `terminal-mermaid-rendering.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-12] ingest | Claude Code hooks that run the repo checks in the sandbox

- `claude-code-hooks-for-checks.md`: new note.
- `agent-sandbox-nono-for-claude.md`: added a `Related:` line.
- `terminal-mermaid-rendering.md`: added a `Related:` line.
- `index.md`: added one line.

## [2026-12-12] ingest | A GitHub App identity for the sandbox agent

- `agent-github-app-identity.md`: new note, with the outcome of PR #648 and a live test.
- `iron-proxy-secret-sources.md`: added a `Related:` line.
- `github-actions-bot-commits-on-pull-requests.md`: added a `Related:` line.

## [2026-12-12] ingest | trivy for the Terraform of gpu-inference, and the next harness controls

- `trivy-terraform-prek-hook.md`: new note.
- `agent-harness-controls.md`: new note, with a status line for the work after it.
- `claude-code-hooks-for-checks.md`: added a `Related:` line.
- `jactionlint-vs-actionlint.md`: added a `Related:` line.
- `agentic-aiops-k3s.md`: added a `Related:` line.

## [2026-12-12] ingest | A SPIFFE ID for the Compose sandbox, with the key out of the agent container

- `agent-sandbox-container-workload-identity.md`: new note.
- `microvm-workload-attestation-spire.md`: added a `Related:` line.
- `agentgateway-spiffe-authz.md`: added a `Related:` line.
- `podman-sandbox-runtimes.md`: added a `Related:` line.
- `mcp-client-workload-identity.md`: added a `Related:` line.

## [2026-12-13] ingest | The agent harness of tfctl-cli, and what a local Terraform harness can take from it

- `tfctl-cli-agent-harness.md`: new note.
- `agent-harness-controls.md`: added a `Related:` line.
- `terraform-saved-plan-oci-artifact.md`: added a `Related:` line.
- `claude-code-hooks-for-checks.md`: added a `Related:` line.

## [2026-12-13] ingest | The Terraform skills of hashicorp/agent-skills, for the HCL of gpu-inference

- `hashicorp-terraform-agent-skills.md`: new note.
- `tfctl-cli-agent-harness.md`: added a `Related:` line.

## [2026-12-13] ingest | mock_provider with command = apply, and what a mock test cannot show

- `hashicorp-terraform-agent-skills.md`: added two rows to the terraform-test table.

## [2026-12-13] ingest | The Terraform MCP server in the agent sandbox

- `terraform-mcp-server.md`: new note.
- `tfctl-cli-agent-harness.md`: added a `Related:` line.

## [2026-12-13] ingest | Terraform custom conditions for the gpu-inference components

- `terraform-custom-conditions.md`: new note.
- `hashicorp-terraform-agent-skills.md`: added a `Related:` line.
- `agent-harness-controls.md`: added a `Related:` line.

## [2026-12-13] ingest | SPIRE x509pop: the messages of one node attestation

- `spire-x509pop-attestation-messages.md`: new note.
- `agent-sandbox-container-workload-identity.md`: added a `Related:` line.
- `index.md`: added a line.

## [2026-12-14] ingest | Upstream tools that compare a Terraform plan with a spec

- `terraform-plan-spec-check-tools.md`: new note.
- `agent-harness-controls.md`: added a `Related:` line.
- `tfctl-cli-agent-harness.md`: added a `Related:` line.
- `terraform-custom-conditions.md`: added a `Related:` line.
- `index.md`: added a line.

## [2026-12-14] ingest | OpenTofu, and open-source tools that check a Terraform plan or HCL against a contract

- `terraform-plan-spec-check-tools.md`: added a `Related:` line.
- `terraform-custom-conditions.md`: added a `Related:` line.
- `hashicorp-terraform-agent-skills.md`: added a `Related:` line.
- `terraform-saved-plan-oci-artifact.md`: added a `Related:` line.
- `opentofu-and-hcl-contract-tools.md`: new note.

## [2026-12-14] ingest | Long-running agent work: stop before compaction, then hand off

- `long-running-agent-handoff.md`: new note.
- `claude-code-hooks-for-checks.md`: added a `Related:` line.
- `agent-harness-controls.md`: added a `Related:` line.
- `index.md`: added a line.

## [2026-12-14] ingest | Terraform policy, Sentinel and test asserts for a Terraform spec check

- `terraform-native-policy-tools.md`: new note.
- `terraform-plan-spec-check-tools.md`: added a `Related:` line.
- `hashicorp-terraform-agent-skills.md`: added a `Related:` line.
- `terraform-custom-conditions.md`: added a `Related:` line.
- `index.md`: added a line.

## [2026-12-15] ingest | The union merge driver of git, and the server-side merge of GitHub

- `github-merge-union-driver.md`: new note.
- `github-actions-bot-commits-on-pull-requests.md`: added a `Related:` line.
- `index.md`: added a line.

## [2026-12-15] ingest | sofka in place of k9s in the agent sandbox

- `agent-sandbox-memory-footprint.md`: added a `Related:` line.
- `sofka-kubernetes-tui.md`: new note.

## [2026-12-15] ingest | A deterministic harness for the Kubernetes manifests of gpu-inference

- `sandbox-least-privilege-kubeconfig.md`: added a `Related:` line.
- `ephemeral-env-platform-gaps.md`: added a `Related:` line.
- `manifest-diff-ci.md`: added a `Related:` line.
- `karpenter-kwok-k3s.md`: added a `Related:` line.
- `agent-harness-controls.md`: added a `Related:` line.
- `opentofu-and-hcl-contract-tools.md`: added a `Related:` line.
- `claude-code-hooks-for-checks.md`: added a `Related:` line.
- `kubernetes-manifest-harness.md`: new note.
## [2026-12-15] ingest | Name checks for the Terraform spec and code of gpu-inference

- `terraform-plan-spec-check-tools.md`: added a `Related:` line.
- `opentofu-and-hcl-contract-tools.md`: added a `Related:` line.
- `terraform-name-check-tools.md`: new note.
## [2026-12-16] ingest | Read the CI result of a PR from the agent sandbox

- `claude-code-hooks-for-checks.md`: added a `Related:` line.
- `kubernetes-manifest-harness.md`: added a `Related:` line.
- `github-ci-result-for-agent-hook.md`: new note.

## [2026-12-16] ingest | prek builtin pattern hooks for one-regex rules

- `trivy-terraform-prek-hook.md`: added a `Related:` line.
- `prek-builtin-pattern-hooks.md`: new note.

## [2026-12-16] ingest | prek nested projects: one hook run for each module

- `prek-builtin-pattern-hooks.md`: added a `Related:` line.
- `trivy-terraform-prek-hook.md`: added a `Related:` line.
- `prek-nested-projects.md`: new note.

## [2026-12-18] ingest | Herdr worktrees in the sidebar

- `herdr-with-nono.md`: added a `Related:` line.
- `herdr-worktrees.md`: new note.

## [2026-12-19] ingest | A rootless container runtime for the agent sandbox

- `agent-sandbox-build-capability.md`: added a `Related:` line.
- `agent-sandbox-container-workload-identity.md`: added a `Related:` line.
- `agent-sandbox-devcontainer-spike.md`: added a `Related:` line.
- `microvm-vs-gvisor-agent-sandbox.md`: added a `Related:` line.
- `nono-docker-socket-block.md`: added a `Related:` line.
- `podman-sandbox-runtimes.md`: added a `Related:` line.
- `readme-audit-2026-11.md`: added a `Related:` line.
- `rootless-runtime-for-sandbox.md`: new note.

## [2026-12-09] ingest | Rootless Docker for the agent sandbox

- Added `rootless-docker-for-the-sandbox.md` and its index line.
- Added a `Related:` line to `agent-sandbox-nono-for-claude.md`, `podman-sandbox-runtimes.md`, `agent-sandbox-build-capability.md` and `agent-sandbox-claude-process-sandbox.md`.

## [2026-12-20] ingest | Link the two rootless Docker notes

- `rootless-docker-for-the-sandbox.md`: added a `Related:` line.

## [2026-12-20] ingest | TTT 2.0 for worktree review

- `vm-editor-ttt.md`: added a `Related:` line.
- `ttt-2-worktree-review.md`: new note.

## [2026-12-20] ingest | TTT 2.0: Markdown, YAML, Terraform and Just

- `ttt-2-worktree-review.md`: added findings 12 to 16.

## [2026-12-20] ingest | Host files for rootless Docker on Arch

- `rootless-runtime-for-sandbox.md`: added a `Related:` line.
- `rootless-docker-host-files.md`: new note.

## [2026-12-20] ingest | k3s: crun as the default runtime, and a group for the admin kubeconfig

- `sandbox-least-privilege-kubeconfig.md`: added a `Related:` line.
- `k3s-crun-and-kubeconfig-group.md`: new note.

## [2026-12-24] ingest | gitleaks and plain Kubernetes Secrets

- `kubernetes-manifest-harness.md`: added a `Related:` line.
- `tfctl-cli-agent-harness.md`: added a `Related:` line.
- `gitleaks-kubernetes-secrets.md`: new note.
## [2026-12-24] ingest | A minimal set of standard validators for a Terraform module

- `terraform-plan-spec-check-tools.md`: added a `Related:` line.
- `terraform-native-policy-tools.md`: added a `Related:` line.
- `terraform-name-check-tools.md`: added a `Related:` line.
- `terraform-custom-conditions.md`: added a `Related:` line.
- `hashicorp-terraform-agent-skills.md`: added a `Related:` line.
- `terraform-module-minimal-validators.md`: new note.
## [2026-12-25] ingest | nono as the native egress and secret layer of the devcontainer

- `agent-sandbox-single-container.md`: added a `Related:` line.
- `agent-sandbox-container-workload-identity.md`: added a `Related:` line.
- `nono-enforcement-and-network.md`: added a `Related:` line.
- `nono-tcp-port-rules.md`: added a `Related:` line.
- `nono-docker-socket-block.md`: added a `Related:` line.
- `nono-native-devcontainer.md`: new note.

## [2026-12-25] ingest | The nono-native spike results
- `agent-sandbox-single-container.md`: a `Related:` line for the race and the `--isolate net` results.
- `nono-docker-socket-block.md`: a `Related:` line for the mount mask.
- `nono-tcp-port-rules.md`: a `Related:` line for the ports in the nono proxy.
- `nono-native-devcontainer.md`: sections 9 to 12, the spike results.

## [2026-12-25] ingest | The payloads of the agent-ops triggers
- `agent-ops-trigger-contracts.md`: a `Related:` line for the HelmRelease key and the revision format.
- `agent-ops-trigger-payloads.md`: new note.
## [2026-12-25] ingest | The shared clone as a way around nono
- `agent-sandbox-single-container.md`: the decision line names ADR 0007.
- `nono-native-devcontainer.md`: section 13, and section 14 (`nono proxy` outside the devcontainer).

## [2026-12-25] ingest | The proxy stays in its container

- `agent-sandbox-single-container.md`: the decision line says that ADR 0007 is rejected.
- `nono-native-devcontainer.md`: section 15, the comparison of the proxy on the host.

## [2026-12-25] ingest | Rootless Podman, a Quadlet proxy and the devcontainer

- `rootless-runtime-for-sandbox.md`: added a `Related:` line. It corrects the `keep-id` and `inhibit_ipv4` points.
- `podman-sandbox-runtimes.md`: added a `Related:` line.
- `zed-dev-containers.md`: added a `Related:` line.
- `agent-sandbox-manifest-spec.md`: added a `Related:` line.
- `nono-native-devcontainer.md`: added a `Related:` line for the seccomp profile.
- `podman-quadlet-devcontainer.md`: new note.

## [2026-12-25] ingest | k3d on rootless Docker and rootless Podman

- `podman-quadlet-devcontainer.md`: added a `Related:` line.
- `rootless-docker-for-the-sandbox.md`: added a `Related:` line.
- `kubernetes-manifest-harness.md`: added a `Related:` line for the rootless point.
- `k3d-rootless-engines.md`: new note.

## [2026-12-26] ingest | Guardrails for a k3d cluster that a cluster admin cannot change

- `sandbox-least-privilege-kubeconfig.md`: added a `Related:` line.
- `k3d-rootless-engines.md`: added a `Related:` line.
- `kubernetes-manifest-harness.md`: added a `Related:` line.
- `kubernetes-guardrails-an-admin-cannot-change.md`: new note.

## [2026-12-27] ingest | Check agent-written Flux manifests before the pull request

- `manifest-diff-ci.md`: added a `Related:` line.
- `kubernetes-manifest-harness.md`: added a `Related:` line.
- `flate-offline-flux-check.md`: new note.

## [2026-12-27] ingest | Check lifecycle, conditions and the backend against the contract

- `terraform-plan-spec-check-tools.md`: added a `Related:` line.
- `terraform-native-policy-tools.md`: added a `Related:` line.
- `terraform-module-minimal-validators.md`: added a `Related:` line.
- `trivy-terraform-prek-hook.md`: added a `Related:` line.
- `terraform-lifecycle-verification.md`: new note.
## [2026-12-27] ingest | k3s in a container on rootless Docker

- `k3d-rootless-engines.md`: added a `Related:` line.
- `kubernetes-guardrails-an-admin-cannot-change.md`: added a `Related:` line.
- `k3s-in-a-rootless-container.md`: new note.
