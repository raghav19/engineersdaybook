# Research index

One line for each note in this folder: the link and the answer of the note. Read this file before you research a topic. The guide `docs/agents/research-wiki.md` says how to keep it current. The log is in [`log.md`](log.md).

Search the notes with the commands in the Search section of that guide.

## Agent sandbox

- [agent-benchmark-low-memory](agent-benchmark-low-memory.md): Variant C has the largest fixed overhead, about 1.78 GiB of requests. k3s itself needs about 1.6 GB.
- [claude-code-hooks-for-checks](claude-code-hooks-for-checks.md): only managed hooks run in the sandbox. A Stop hook runs prek and blocks with exit 2. `stop_hook_active` stops a loop.
- [github-ci-result-for-agent-hook](github-ci-result-for-agent-hook.md): `curl` to `api.github.com` gives the check runs of a PR commit and the job log (a 302 to `*.blob.core.windows.net`). Print the step output before `##[error]`, not the end of the log. The `timeout` of an `asyncRewake` hook has no documented upper limit.
- [agent-harness-controls](agent-harness-controls.md): 16 harness controls ranked for this repo. First: a required `prek` check on `main` (done), a read-only AWS role for the sandbox, and a guard on edits of `prek.toml` and tests.
- [long-running-agent-handoff](long-running-agent-handoff.md): `autoCompactEnabled: false` or `DISABLE_AUTO_COMPACT=1` turns off auto-compaction. `PreCompact` exit 2 blocks it. `SessionStart` matcher `compact` re-injects context. Only the status line gets `context_window.used_percentage`. A fresh `claude -p` per session is the loop. The two Anthropic posts are not checked (`403`).
- [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): The tfctl harness is a skill and a CLI that is safe for an agent, not an agent loop. Its main control is a session grant for API deletes, "a safety rail, not a security boundary". Most code needs HCP Terraform. The patterns map to a `PreToolUse` hook, the IAM role, `terraform plan -json` and `-detailed-exitcode`, conftest, a project skill and evals.
- [agent-sandbox-claude-process-sandbox](agent-sandbox-claude-process-sandbox.md): Claude alone can run in `bwrap` on `runc`, but the container then needs weaker Docker profiles. Landlock cannot block Unix sockets by path on kernel 6.12. gVisor makes process starts about 13 times slower here.
- [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): nono can sandbox Claude alone on `runc` with the default Docker profiles. Turn on Unix socket mediation. Keep iron-proxy for egress. A spike on `runc` blocked outer sockets, signals and files.
- [rootless-docker-for-the-sandbox](rootless-docker-for-the-sandbox.md): The sandbox can run on rootless Docker with four changes: uid ACLs, `cpu` delegation, `host-gateway-ip` for k3s, and a socket ACL. The socket still gives your full user power.
- [herdr-with-nono](herdr-with-nono.md): Herdr detection and socket safety for agents in nono.
- [herdr-worktrees](herdr-worktrees.md): Herdr shows a worktree only after `New worktree` or `Open worktree...` (or the CLI). `[worktrees] directory` sets where the sidebar makes checkouts.
- [nono-enforcement-and-network](nono-enforcement-and-network.md): Landlock and seccomp in the agent; the nono proxy and approvals are off; iron-proxy stays the only way out.
- [nono-deny-and-buildx-builder](nono-deny-and-buildx-builder.md): rootless BuildKit for your shell; `filesystem.deny` keeps the agents from its socket and the docker config.
- [nono-docker-socket-block](nono-docker-socket-block.md): nono 0.83 blocks a host Unix socket (Docker, BuildKit) with a seccomp notifier, not Landlock; a live race won ~25%; the kernel fix (ABI 9) waits for nono #2080 and PR #2391.
- [nono-tcp-port-rules](nono-tcp-port-rules.md): `connect_port` limits the agents to the proxy port, and `listen_port` alone limits nothing.
- [agent-sandbox-single-container](agent-sandbox-single-container.md): keep two containers; nono cannot replace iron-proxy and the internal network.
- [nono-native-devcontainer](nono-native-devcontainer.md): a spike on rootful Docker passes: the agent alone in nono `--isolate net`, with the nono proxy as its only network and one seccomp change. Section 12 has the target profile, and a credential service on a socket behind a mount mask. Section 13: a planted git config runs outside nono. Section 14: `nono proxy` outside the devcontainer, the design of ADR 0007. The cost of the proxy in the devcontainer: your shell can read the tokens and has open egress. Not a replacement for a wall around the whole container. Section 15: iron-proxy stays in its container; the proxy on the host gave no more protection.
- [iron-proxy-secret-sources](iron-proxy-secret-sources.md): no Bitwarden source; each source caches the value in memory, with an optional `ttl` refresh; no fetch per request.
- [iron-proxy-aws-auth](iron-proxy-aws-auth.md): the transform `aws_auth` signs AWS calls again. `credential_process` gives it Identity Center role credentials.
- [aws-mcp-server-through-iron-proxy](aws-mcp-server-through-iron-proxy.md): `mcp-proxy-for-aws-cli` signs with the placeholder keys; `aws_auth` signs again for `aws-mcp.us-east-1.api.aws`; the role needs no extra IAM action.
- [agent-sandbox-startup-time](agent-sandbox-startup-time.md): measured start times of Claude Code in nono; a 1 s start is not reliable.
- [agent-sandbox-shell-completion-cost](agent-sandbox-shell-completion-cost.md): the skim `**` completion slowed each new shell; load bash-completion at the first Tab.
- [agent-sandbox-build-capability](agent-sandbox-build-capability.md): Sources rarely cover builds. Code builds and package installs are normal behind a host allowlist.
- [agent-sandbox-devcontainer-spike](agent-sandbox-devcontainer-spike.md): The Compose sandbox on Docker internal networks keeps iron-proxy as the only way out.
- [agent-sandbox-egress-survey](agent-sandbox-egress-survey.md): Other sandbox projects agree in part that the gateways own prompt injection and URL exfiltration. The belief is half right.
- [agent-sandbox-incidents](agent-sandbox-incidents.md): Prompt injection and supply-chain attacks on coding agents are real and frequent. The model alone cannot stop them.
- [agent-sandbox-manifest-spec](agent-sandbox-manifest-spec.md): No standard describes the whole sandbox in one OCI manifest. The Docker Sandbox Kit spec is the closest.
- [agent-sandbox-memory-footprint](agent-sandbox-memory-footprint.md): The agent container died from its memory limit (OOMKilled) with about 5 Herdr terminals. Image size does not set RAM use.
- [agent-sandbox-prompt-and-finder](agent-sandbox-prompt-and-finder.md): prmt and skim replace starship and fzf. Keep the mise cache and drop the other two. The old prompt hung under VS Code integration.
- [sofka-kubernetes-tui](sofka-kubernetes-tui.md): sofka replaces k9s in the sandbox. Its binary is about 107 MiB smaller. Upstream measured about 414 MiB less RSS while the TUI runs.
- [agent-sandbox-read-egress-scope](agent-sandbox-read-egress-scope.md): For open read egress, the layer above the sandbox owns four of the seven risks. The sandbox must add one control and check one item.
- [agent-substrate](agent-substrate.md): "Agent Substrate" is a real project (`agent-substrate/substrate`, Apache-2.0) for agents on Kubernetes.
- [kubernetes-agent-sandbox](kubernetes-agent-sandbox.md): `kubernetes-sigs/agent-sandbox` is a controller with four CRDs for isolated, stateful, singleton workloads.
- [microsandbox-credential-injection](microsandbox-credential-injection.md): microsandbox injects secrets but holds no login. A live rotation reaches only new connections.
- [microvm-vs-gvisor-agent-sandbox](microvm-vs-gvisor-agent-sandbox.md): Stay on gVisor. The host has no `/dev/kvm`, so no microVM can start. The Firecracker Docker path is dead. Kata breaks the shared builder socket.
- [podman-sandbox-runtimes](podman-sandbox-runtimes.md): One Compose file can replace the microVM. The final design is Docker with gVisor. The spikes G1 and G2 replaced the early verdict that gVisor does not fit.
- [remote-buildkit-for-agent-sandbox](remote-buildkit-for-agent-sandbox.md): `podman build` cannot use a remote BuildKit. Use `buildctl`.
- [sandbox-least-privilege-kubeconfig](sandbox-least-privilege-kubeconfig.md): Remove the admin kubeconfig. Give the agent one ServiceAccount with a custom ClusterRole and short-lived tokens.
- [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): Move to rootless Docker on `runc`. Compose, the devcontainer CLI and VS Code stay. Limits work on `runc` with cgroup v2 and systemd. Docker has no `keep-id`, so the agent becomes a subuid that owns no host file. The secret ACLs, the k3s path, the BuildKit socket and the volumes need work. Kiri is rootful.
- [rootless-docker-host-files](rootless-docker-host-files.md): `docker-rootless-extras` ships the user units `docker.service` and `docker.socket`. The Docker docs give `Delegate=cpu cpuset io memory pids`. `host-gateway-ip` is a legacy key that still works.
- [k3d-rootless-engines](k3d-rootless-engines.md): the k3d docs do not mention rootless Docker, and call Podman experimental. k3d v5.9.0 works on rootless Docker 29.10.1 in a local test. kind documents rootless Docker.
- [podman-quadlet-devcontainer](podman-quadlet-devcontainer.md): iron-proxy can be a Quadlet unit on rootless Podman while the devcontainer CLI, VS Code or Zed creates the agent. Use `--userns=host` in `runArgs`. The open bug #1236 can hang `devcontainer up`. VS Code does not officially support Podman.

## Identity

- [agentgateway-spiffe-authz](agentgateway-spiffe-authz.md): agentgateway ends mTLS with a SPIRE SVID and gives CEL the caller ID as `source.spiffeId`.
- [mcp-client-workload-identity](mcp-client-workload-identity.md): Keep two identities, the SVID and the user JWT, and join them at the gateway. The note puts the SVID in Envoy. Later notes changed where the SVID key lives.
- [microvm-workload-attestation-spire](microvm-workload-attestation-spire.md): SPIRE 1.15.5 has no workload attestor for a VM.
- [agent-sandbox-container-workload-identity](agent-sandbox-container-workload-identity.md): SPIRE v1.16.0 has no VM attestor, and the Broker API is still experimental. A host agent with the `docker` attestor can attest a Compose container through a mounted socket. iron-proxy cannot send a client certificate. ghostunnel v1.12.0 holds the SVID in memory. agentgateway v1.8.1 keeps `source.spiffeId` and has no federation.
- [spire-x509pop-attestation-messages](spire-x509pop-attestation-messages.md): SPIRE x509pop node attestation is one unauthenticated gRPC stream: the certificate chain and a CSR, a 32-byte nonce challenge, the signed SHA-256 of both nonces. The CLI JSON uses the proto field names.
- [github-oidc-aws-trust-claims](github-oidc-aws-trust-claims.md): A GitHub Actions token has `sub` `repo:<org>/<repo>:environment:<name>` when the job uses an environment. A repository can change the `sub` template. IAM trust policies can also check `ref`, `repository`, `environment` and `workflow`. `configure-aws-credentials` sends the audience `sts.amazonaws.com` by default.
- [agent-github-app-identity](agent-github-app-identity.md): The sandbox agent pushes and opens PRs as a GitHub App bot. A host script mints a 1-hour installation token, and the proxy reads it from a file with `ttl: 5m`. iron-proxy cannot mint the token. A fine-grained PAT of a machine user does not fit a personal repository.

## Flux and manifests

- [app-of-apps](app-of-apps.md): The pattern comes from Argo CD. In Flux it is a `Kustomization` that applies a folder of `Kustomization` objects.
- [flux-app-of-apps-equivalent](flux-app-of-apps-equivalent.md): The Flux equivalent is a root `Kustomization`. `ResourceSet` is the closest match to `ApplicationSet`.
- [manifest-diff-ci](manifest-diff-ci.md): Remove `changed`. Run every component with one short `diff-report` loop.
- [rendered-manifest-pattern](rendered-manifest-pattern.md): Render the manifests in CI so the GitOps tool applies plain YAML that people can review.
- [config-layering-terraform-flux](config-layering-terraform-flux.md): All sources keep the scope of a value apart from the unit of deploy. `persistent` and `foundation` are not clear names. The proposal for the GPU lab: Terraform roots `account`, `artifacts`, `network` and `cluster`, Flux groups `infrastructure` and `apps`, and value levels `defaults`, `envs` and `regions` in an ordered placement list.
- [ephemeral-env-platform-gaps](ephemeral-env-platform-gaps.md): The manifests pass `flux-schema validate`. `publish` and `up` refuse to run in the sandbox VM.
- [agent-ops-trigger-contracts](agent-ops-trigger-contracts.md): An Alertmanager webhook has a `groupKey`, and a Flux Kustomization event names the revision. The key of a HelmRelease event is not checked. The note also has the facts of the Bookinfo and Boutique manifests.
- [kubernetes-manifest-harness](kubernetes-manifest-harness.md): `flux-schema validate` checks unknown fields, types and CRD CEL rules offline, but its catalogs float, and no catalog has Envoy AI Gateway. Pin the schemas with `flux schema extract crd`. Admission webhooks need a server dry run with write RBAC. The live gate is pull-only: the agent pushes a preview tag, Flux on a disposable kind cluster applies it, and the agent reads `kubectl wait`. kind over k3s.
- [flate-offline-flux-check](flate-offline-flux-check.md): `flate test all` renders the Flux tree of agent-ops with its charts in 2 s, and fails on a wrong path or a wrong chart value. `flate diff all --base main` shows each change for the review. Neither one finds a route to a wrong service. A partial `spec.yaml` works too, but it is long.
- [gitleaks-kubernetes-secrets](gitleaks-kubernetes-secrets.md): gitleaks finds a plain `Secret` only when `data:` is near `kind: Secret`. It misses `stringData:` and a Helm-rendered Secret. A separate check on `rendered.yaml` is necessary.

## Kubernetes autoscaling

- [karpenter-eks-design-rules](karpenter-eks-design-rules.md): Install Karpenter with Helm, not as an EKS add-on. A requirement narrows the catalog. A zone that a NodePool lists but nobody offers still counts for a spread.
- [karpenter-kwok-k3s](karpenter-kwok-k3s.md): Karpenter v1.15.2 with its KWOK provider runs on k3s v1.37.2. You build the image with `ko`. Repair now obeys budgets, and the CapacityBuffer API is `v1beta1`.
- [keda-llm-inference-autoscaling](keda-llm-inference-autoscaling.md): KEDA v2.21.1 scales vLLM pods with the Prometheus scaler. Only the EPP flow-control queue can start a pod from zero, because the EPP holds the requests. vLLM metrics cannot. The default request TTL of 60 s is shorter than a cold start.

## GPU inference

- [gpu-inference-stack](gpu-inference-stack.md): Qwen3.8-27B-FP8 has 16 full-attention layers, 32 KiB of FP8 KV for each token and a 30.9 GB checkpoint. vLLM v0.35.0 caches prefixes of hybrid models by default. EKS 1.37 supports image volumes and SOCI parallel pull. An uncached 1M prompt takes minutes; only a cache hit is fast.
- [vllm-prefix-cache-vs-anthropic-prompt-caching](vllm-prefix-cache-vs-anthropic-prompt-caching.md): Both reuse the KV cache of a byte-identical prefix. vLLM caches by default with no TTL and no price, shared by all users of a pod. Anthropic caches on `cache_control`, with a 5-minute or 1-hour TTL, a write premium and a cache for each workspace.
- [epp-pod-selection-and-prefix-affinity](epp-pod-selection-and-prefix-affinity.md): Envoy AI Gateway v1.3.0 calls the EPP over `ext_proc` and sends the request to the pod IP in `x-gateway-destination-endpoint`. It ignores `failureMode`. The llm-d-router v1.1.0 EPP picks the highest weighted sum of queue (2), KV cache use (2) and prefix match (3). The prefix score comes from an index of its own routing history. Load can move a chat to the other pod, so a session pin needs `session-affinity-scorer`.
- [k6-llm-load-test](k6-llm-load-test.md): k6 v2.4.0 cannot read a stream natively. Use the community extension xk6-sse v0.2.0 (`k6/x/sse`), which k6 loads by itself. It opens a new TLS connection for each request. `timings.waiting` is not TTFT. Use arrival-rate executors for a ramp and a spike, `constant-vus` for sessions. k6 v3 will remove the remote-write output. Its Trend default sends only `p(99)`.
- [eks-gpu-ami-family](eks-gpu-ami-family.md): Both families have NVIDIA AMIs with the R580 driver for L40S and L4, SOCI parallel pull and Karpenter RAID0. Only Bottlerocket has the device plugin in the AMI. The recommendation is AL2023 on all nodes, with the GPU AMI pinned to v20261112.
- [terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md): A saved plan holds the configuration, the prior state, the lock file and the variables, with sensitive values in plain text. `apply <planfile>` refuses another Terraform version, other locks and a changed state ("Saved plan is stale"), but does not check the commit. Only tfaction applies the PR plan after the merge. Owner decision: plan from the host or the sandbox, `crane` to a private GHCR package, apply the reviewed plan by digest after the merge, one environment.
- [aws-vpc-eks-lab-facts](aws-vpc-eks-lab-facts.md): AWS has a regional NAT gateway that needs no public subnet. Each subnet loses 5 IPs. The S3 gateway endpoint is free and works in one region. Terraform 1.11 locks S3 state with `use_lockfile`. EKS can run ACK as a managed capability.
- [ecr-vpc-endpoints](ecr-vpc-endpoints.md): ECR has two interface endpoints (`ecr.api`, `ecr.dkr`) and no gateway endpoint. ECR keeps the image layers in S3, so the free S3 gateway endpoint carries most of the bytes of a pull.
- [aws-lab-cost-and-ecr-facts](aws-lab-cost-and-ecr-facts.md): In us-east-1 a NAT gateway costs $0.045 per hour and per GB, a public IPv4 address $0.005 per hour, an interface endpoint $0.01 per hour for each AZ. A cost allocation tag needs activation and up to 48 hours. ECR lifecycle rules run in priority order. The `freetier` and `bcm-dashboards` APIs use `*.api.aws` hosts.
- [s3-model-loading-runai-vs-mountpoint](s3-model-loading-runai-vs-mountpoint.md): The Run:ai streamer loads tensors from S3 with its own concurrency into GPU memory. The Mountpoint for S3 CSI driver is a file system with parallel range GETs (16 operations by default) and prefetch. It has static provisioning only. The streamer stays weight path A.
- [eks-ami-pin-bot](eks-ami-pin-bot.md): The `awslabs/amazon-eks-ami` tag `vYYYYMMDD` is the Karpenter alias version. Renovate can track it with a regex manager, `github-releases` and `loose` versioning, with no AWS credentials. An SSM workflow needs an AWS role. Do not auto-merge: no check boots a GPU node.
- [aws-edge-protection-nlb](aws-edge-protection-nlb.md): Shield Standard protects every AWS resource from L3 and L4 DDoS at no charge. WAF cannot attach to an NLB. CloudFront with WAF can use an internal NLB as a VPC origin. The CloudFront response timeout is 30 seconds by default.
- [nlb-idle-timeout-and-eks-endpoint-access](nlb-idle-timeout-and-eks-endpoint-access.md): The NLB closes a TCP connection after 350 s with no data, up to 6000 s, and a TLS listener cannot change it. EKS with public and private access sends node traffic to the private endpoint, and public access CIDRs limit `kubectl`. Prometheus can take remote writes.
- [eks-private-endpoint-laptop-access](eks-private-endpoint-laptop-access.md): With the public endpoint off, public DNS gives the private IP, and `kubectl` must come from the VPC or a connected network. Session Manager forwards a local port to the private endpoint through an instance with no inbound port. `tls-server-name` in kubeconfig keeps the certificate check.
- [agentgateway-security-policies](agentgateway-security-policies.md): agentgateway v1.8.1 has API key and JWT authentication, rate limits by requests or tokens with a CEL key, prompt guards and TLS settings. A Gateway gets a generated Service that `AgentgatewayParameters` can patch.
- [envoy-ai-gateway-inference-and-waf](envoy-ai-gateway-inference-and-waf.md): Envoy AI Gateway v1.3.0 (Agent Router): InferencePool routes, token costs, token limits with Redis, SecurityPolicy and the Coraza Wasm filter.
- [gateway-api-keys-and-client-ip-sources](gateway-api-keys-and-client-ip-sources.md): An Envoy Gateway API key is a random string, and each Secret entry name is the client ID. ESO v2.15.0 copies a JSON secret of Secrets Manager into that Secret with Pod Identity. The AWS Load Balancer Controller v3.7.0 attaches a security group by its `Name` tag, so the client IP stays in Terraform.
- [envoy-ratelimit-redis-token-limit](envoy-ratelimit-redis-token-limit.md): The token limit is a fixed hourly window in Redis: `INCRBY` and `EXPIRE` on one key for each client and hour. The request check adds 0, the response adds its tokens after the stream, and Envoy fails open by default.
- [waf-and-dos-placement-in-kubernetes](waf-and-dos-placement-in-kubernetes.md): The CNCF guidance on where to put a WAF and DoS protection, and how this lab maps to it.
- [llm-mcp-guardrails-upstream](llm-mcp-guardrails-upstream.md): No upstream Kubernetes project released an API for LLM guardrails. Gateway API has only pre-routing filters. `XAccessPolicy` authorizes MCP tools. Agent Router `GuardrailPolicy` is an open PR. Today, use ExtProc or a dynamic module.

## Agent ops

- [agentic-aiops-k3s](agentic-aiops-k3s.md): Read-only tools such as `kubernetes-mcp-server`, k8sgpt and kubectl-ai run on k3s with little effort. kagent 1.x is high effort. Many tools have a human approval step.
- [k3s-crun-and-kubeconfig-group](k3s-crun-and-kubeconfig-group.md): A k3s config drop-in sets `default-runtime: crun` and limits the admin kubeconfig to one group. Write the mode as a quoted string.

## Tools and conventions

- [headroom](headroom.md): Headroom works in the sandbox. The short trial saved 1.11%, not 15%.
- [llm-wiki-gist-comments](llm-wiki-gist-comments.md): The comments on the gist report no need for embeddings or `qmd` at our size. They suggest more lint checks and a check on the ingest steps.
- [llm-wiki-openwiki](llm-wiki-openwiki.md): Karpathy's LLM Wiki is an idea file. OpenWiki is a separate CLI that documents a code base.
- [playwright-mcp](playwright-mcp.md): Do not add Playwright MCP now. The repo has no web UI to test.
- [prek-builtin-pattern-hooks](prek-builtin-pattern-hooks.md): prek 0.6.1 `require-pattern` and `deny-pattern` check one regex in each changed file with no script. They cannot find a missing file.
- [prek-nested-projects](prek-nested-projects.md): prek calls a hook once with all changed files. A `prek.toml` in each module makes one run for each module, with no loop in the script.
- [python-conventions](python-conventions.md): The repo already follows the Python rules. Only the rule text and three small gaps were missing.
- [terminal-mermaid-rendering](terminal-mermaid-rendering.md): Use the Claude Code plugin `ejklock/claude-mermaid-render` in `unicode` mode. Herdr shows only images in the Kitty graphics format.
- [mermaid-parse-check](mermaid-parse-check.md): `mmdc` needs Chrome. `mermaid.parse()` runs in Node only with jsdom. `@mermaid-js/parser` has no flowchart or sequence grammar. Use `@mermaid-lint/cli` 0.53.1 from mise as a `system` hook, after a check.
- [trivy-terraform-prek-hook](trivy-terraform-prek-hook.md): Use the upstream hook `terraform_trivy` with `--misconfig-scanners=terraform --skip-check-update --skip-version-check --disable-telemetry`, so it needs no network. Expect `AWS-0132` and `AWS-0089` on the state bucket. Not run yet.
- [terraform-mcp-server](terraform-mcp-server.md): `terraform-mcp-server stdio --toolsets=registry` gives 9 read-only registry tools with no token. The write and delete tools need HCP Terraform and `ENABLE_TF_OPERATIONS`. mise installs it with `http:` and a checksum.
- [terraform-custom-conditions](terraform-custom-conditions.md): A precondition checks an assumption, a postcondition a guarantee, a `check` block only warns. The note maps each kind to the gpu-inference components, and tests each condition with `expect_failures` and `command = plan`.
- [terraform-plan-spec-check-tools](terraform-plan-spec-check-tools.md): No upstream tool removes all of `check-spec/terraform.py`, because no Terraform output shows `lifecycle` or the backend. conftest with one generic Rego file covers the five rules. Asserts in a `.tftest.hcl` file cover three. CUE is a medium fit, and JSON Schema, jq, trivy and checkov are poor fits.
- [opentofu-and-hcl-contract-tools](opentofu-and-hcl-contract-tools.md): OpenTofu v1.13.11 is not a drop-in: `tofu test` crashes on the `import` block of the `account` mock tests, and OpenTofu has no policy engine. A Chainsaw assertion tree on the planned values, plus `yq -p hcl` for `lifecycle` and the backend, keeps rules 1 to 5 of the spec check with no Rego. No tool checks the spec against the provider schema.
- [terraform-native-policy-tools](terraform-native-policy-tools.md): Terraform policy (`tfpolicy`) and Sentinel ship under a HashiCorp EULA, so they are out. Test asserts keep rules 2, 3 and 4, and give clear errors for rules 1 and 5 and for an undeclared resource. The Kyverno CLI, KICS and Steampipe are poor fits.
- [terraform-name-check-tools](terraform-name-check-tools.md): A name from a config value needs a plan-only Terraform run (missing values, provider validators) and tflint-ruleset-aws with `--var-file` (S3 bucket rules). The ADR 0017 house style stays in `check-names.py`. tflint has regular releases. checkov YAML is too long for the name rules.
- [terraform-module-minimal-validators](terraform-module-minimal-validators.md): Plain `terraform test` asserts with `mock_provider` and `command = plan`, plus the upstream hooks of today (fmt, validate, tflint, trivy, `deny-pattern`), replace the spec contract. Delete `spec.yaml`, `inputs.tfvars`, the two scripts, their bats tests and three module hooks. One gap: no tool stops an extra resource.
- [hashicorp-terraform-agent-skills](hashicorp-terraform-agent-skills.md): Of the 16 Terraform skills in `hashicorp/agent-skills`, `terraform-style-guide` and `terraform-test` fit the HCL of gpu-inference. They do not agree with the repo on `versions.tf`, the test file names, and the default `apply` mode of a test.
- [typer-ty-tools](typer-ty-tools.md): All four build tools use typer and type hints. The build fails on a missing or wrong hint.
- [zed-dev-containers](zed-dev-containers.md): On the machine that runs Docker, Zed `v1.32.0` parses the sandbox `devcontainer.json`. `customizations.zed` takes only extensions. Zed has no activity bar. It cannot open a dev container on an SSH host (#59500).
- [vscode-git-worktrees](vscode-git-worktrees.md): VS Code lists every worktree from `.git/worktrees/`, at any path, but a path inside `.git/` breaks the list. The Worktrees section is off by default. VS Code puts its own worktrees in `<repo>.worktrees`.
- [vm-editor-options](vm-editor-options.md): Use Fresh as the editor in the sandbox VM.
- [vm-editor-ttt](vm-editor-ttt.md): Use TTT in place of Fresh.
- [ttt-2-worktree-review](ttt-2-worktree-review.md): Set up TTT 2.0 in the devcontainer sandbox to review a worktree, with Python and Bash.
- [jactionlint-vs-actionlint](jactionlint-vs-actionlint.md): use jactionlint with the profile `correctness` for the workflow hook; mise marks actionlint as deprecated.
- [drawio-cli-export](drawio-cli-export.md): `drawio -x` exports one page in each call, numbered from 1, and puts a random ID in each SVG. drawio-exporter, the rlespinasse Docker image, the HKUDS skill `cli-anything-drawio` and the official draw.io plugin wrap draw.io desktop. Each tool found needs a browser engine.

- [github-actions-bot-commits-on-pull-requests](github-actions-bot-commits-on-pull-requests.md): A `GITHUB_TOKEN` commit to a pull request makes a `pull_request` run that waits for approval. A GitHub App token removes the prompt. A guard on `github.actor` stops a pin loop. `gh api` contents commits are signed. No subfolders in `.github/workflows/`.
- [github-merge-union-driver](github-merge-union-driver.md): GitHub ignores `merge=union` on its server, so a PR with a conflict only in `index.md` or `log.md` stays conflicting. A local `git merge` uses it. In `log.md`, the earlier entry loses its shared closing line and the blank line before the next heading.

## Repo docs

- [readme-audit-2026-11](readme-audit-2026-11.md): A check of each project README against its code, with a verdict for each project.
- [root-readme-index](root-readme-index.md): Write a manual index for the root README, with one table for each theme.
