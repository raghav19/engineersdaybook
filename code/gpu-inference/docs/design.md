# Design of the GPU inference lab

Status: final for review. The network is in [the network doc](network.md).

## The problem

- A coding agent sends long prompts. The user waits for the first token, and the wait grows with the prompt length.
- GPU time is expensive. A GPU node must run only while a model needs it.
- Many speed-ups exist (FP8, caching, routing), but they are hard to compare without the same model, the same GPU and the same test.
- A lab on AWS must be safe (no node on the internet) and must stay inside $100.

## The solution approach

- Serve one model with vLLM on EKS. Add one speed-up at a time (a **rung**) and measure TTFT and TTFO after each one.
- Terraform builds only the base: the network, the cluster and Flux. Flux applies all the rest from Git. ACK creates the AWS resources that the add-ons need.
- Karpenter starts a spot GPU node when a model pod waits, and deletes the node when it is empty.
- A load client on your laptop measures TTFT and TTFO through the public URL, the same path as a user ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)). Prometheus and Grafana show them live during each load test.
- After the ladder, KEDA scales each model pool from zero, and Karpenter adds the GPU nodes ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)).
- One OpenAI-compatible URL serves more than one model. The gateway selects the model pool by the `model` field.
- `just up` builds the lab each day. `just down` deletes it. Only S3, ECR and the budget stay.

## The picture

![Architecture of the GPU inference lab](diagrams/architecture.svg)

The network detail is in [the network doc](network.md). The path of one request is in [the concepts doc](concepts.md).

## The cast

Outside AWS:

- **Your laptop**: runs OpenCode, the load client, `kubectl` and a browser for Grafana.
- **GitHub**: holds the repo. A CI job checks the manifests and pushes them as an OCI artifact.
- **GHCR**: stores the OCI artifact that Flux reads.
- **Hugging Face**: the source of the model weights. A Job copies them to S3 one time.

In the AWS region, outside the VPC:

- **EKS control plane**: the Kubernetes API. AWS runs it. The endpoint is private only. Your laptop reaches it through a Session Manager tunnel.
- **S3 buckets**: the model weights (`storage`, one in each region) and the Terraform state (`bootstrap`, one in each account). They stay.
- **ECR**: the vLLM image, the model image and the Coraza Wasm filter. It stays.
- **Budget**: sends an email at $50 and $80. It stays.
- **IAM roles, SQS queue, EventBridge rules**: ACK creates them each day for Karpenter and vLLM.

In the VPC (detail in [the network doc](network.md)):

- **Public subnets**: a NAT gateway in each AZ, the internet gateway and, from Day 3, the NLB.
- **Private subnets**: all nodes. No node has a public IP. Each one uses the NAT gateway of its own AZ.
- **S3 gateway endpoint**: S3 traffic stays inside AWS and costs no NAT charge.

On the system node (t4g.large, on-demand):

- **Flux**: applies the OCI artifact to the cluster.
- **ACK controllers**: turn Kubernetes objects into AWS resources.
- **Karpenter**: starts and stops the GPU nodes.
- **External Secrets Operator**: copies the API keys from AWS Secrets Manager into the cluster each day.
- **KEDA**: sets the pod count of each model pool from the queue of the endpoint picker. Day 3 adds it for the test pool, and Day 5 for each model pool.
- **Envoy AI Gateway** (on Envoy Gateway): the OpenAI-compatible URL. It selects the model pool. In each pool, the endpoint picker selects the pod that has the prompt prefix in its cache. It holds the requests while the pool has no pod. The Coraza WAF filter runs inside its Envoy.
- **Prometheus and Grafana**: collect and show the metrics.
- **Rate limit service and Redis**: keep the token counts for the token limits. Day 3 adds them.
- **Jobs**: the weights copy and the pre-warm.

On the GPU nodes (spot):

- **vLLM pods of Qwen3.8-27B-FP8**: on g6e (1 × L40S, 48 GB). One pod for rungs 1 to 6, two pods for routing.
- **The 1M-context session**: one pod on g6e.12xlarge (4 × L40S).
- **vLLM pod of Qwen3.5-9B**: on g6 (1 × L4, 24 GB). Phase 12 only.
- **NVIDIA device plugin**: tells Kubernetes how many GPUs a node has.

## The flow in phases

### Each day: the build order

![GitOps flow: from a commit to the cluster, and the build order](diagrams/gitops-flow.svg)

In the cluster, each step needs the step above it. Flux keeps this order with `dependsOn`. `just down` deletes in the reverse order ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)).

### Each change: from Git to the cluster

```mermaid
sequenceDiagram
  participant You
  participant GH as GitHub CI
  participant OCI as GHCR
  participant Flux
  participant K8s as Cluster
  participant AWS
  You->>GH: git push (one rung = one commit)
  GH->>GH: check the manifests
  GH->>OCI: push the OCI artifact
  Flux->>OCI: pull the new artifact
  Flux->>K8s: apply the manifests
  K8s->>AWS: ACK creates or changes AWS resources
```

A broken manifest stops at the CI check. It never reaches the cluster.

### Each value: from a root or an overlay to the cluster

```mermaid
flowchart LR
  m["modules/: the code and the defaults of all environments"] --> r["accounts/dev/envs/dev/us-east-1/cluster/: a module block with the values"]
  r -->|"terraform apply"| aws["AWS"]
  b["kubernetes/addons/karpenter/base/"] --> e["envs/dev/: the versions of dev"]
  e --> o["envs/dev/us-east-1/: the values of the region"]
  o -->|"publish-artifact, stack-composer"| f["Flux"]
```

The values are in the files that use them. No tool merges them ([#736](https://github.com/raghav19/engineersdaybook/issues/736)).

- **A Terraform root holds the values.** Each environment, region and component has a root: `accounts/<account>/envs/<env>/<region>/<component>/`. Its module block gives the values as literals.
- **A module default holds a value that is the same in all environments.** Examples: the subnet sizes and the bucket rules.
- **A version has no default.** Each root names its Kubernetes, chart, image and AMI versions. So an upgrade is one PR for each environment: `dev`, then `preprod`, then `prod`.
- **A module finds the facts of the account and the region.** Data sources give the region code (from the AZ IDs, [ADR 0017](adr/0017-names-from-the-project-and-the-region-code.md)), the account ID and the AZs. A root does not give them.
- **One backend file for each account.** `accounts/<account>/backend.s3.tfbackend` names the state bucket of the account. A root in `envs/` names only its state key, `<env>/<region>/<component>.tfstate`.
- **Kustomize stacks the overlays.** `base/` holds what all environments share. `envs/<env>/` holds the versions of the environment. `envs/<env>/<region>/` holds the values of the region.
- **Some values are in two places.** The cluster name is in the Terraform root and in the overlay. These values change almost never, so the lab accepts the copy.
- **The roots use local paths to `modules/`.** A change to a module goes to each environment by commit. With a second environment, CI applies the same commit of `main` to `dev`, then `preprod`, then `prod`, with an approval before each one.

### Environments and accounts

- **One account can hold more than one environment.** The lab account is `dev`. A new environment selects its account in its own PR (ADR 0018).
- **`bootstrap` is one root for each account.** It calls `modules/storage/s3/` for the state bucket of the account. Later it also holds the CI identity, the budgets and the AMI bot role.
- **Your credentials select the account.** On the host, `AWS_PROFILE` selects it. In CI, the OIDC role of the account selects it. No account ID is in Git.
- **Each name has the environment.** The cluster of `dev` in `us-east-1` is `gpu-inference-dev-use1`. A bucket name is global, so the state bucket has the account: `gpu-inference-dev-tfstate`.
- **The lab today is `dev`** in the `dev` account, in `us-east-1`.

### Each request: the front door

```mermaid
flowchart LR
  c["Load client or OpenCode on your laptop"] -->|"HTTPS"| n["NLB (L4): SG allows only your IP"]
  n -->|"TCP, client IP kept"| g["Envoy AI Gateway (L7): API key, Coraza WAF, routing"]
  g -.->|"token counts"| r["Rate limit service + Redis"]
  g --> v["vLLM pod"]
```

The lab has no web UI. The client is the load client or OpenCode, and it calls the OpenAI-compatible API. This path exists from Day 3, before rung 1, so every rung is measured on it ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)). The WAF filter and the token limits also come on Day 3.

There is one L7 hop: Envoy, run by Envoy AI Gateway. The NLB only forwards packets.

- **NLB (L4)**: you do not design it. The `EnvoyProxy` object gives Envoy a Service of type `LoadBalancer`, and AWS makes it an NLB. Another cloud makes its own L4 load balancer from the same manifest.
- **Who can connect**: a security group that Terraform makes at `just up` allows only your IP. The Service names the group. Your IP is never in Git ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- **L3 and L4 DDoS**: AWS Shield Standard protects the NLB with no setup and no charge.
- **All L7 protection is in the gateway**, as policy objects in Git ([ADR 0010](adr/0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md)). A `SecurityPolicy` checks the API key. External Secrets Operator copies the keys from Secrets Manager. A `BackendTrafficPolicy` limits the tokens of each user.
- **The WAF is a filter, not a hop**. An `EnvoyExtensionPolicy` loads the official Coraza Wasm filter with the OWASP Core Rule Set into Envoy. No separate WAF pod exists.
- **No prompt guards** in this lab. Envoy AI Gateway has none built in.

The settings of each filter and the traps are in [the front door](front-door.md).
- **No ALB and no CloudFront** ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)). They add a second L7 hop and an AWS-only edge.

### Each request: TTFT and TTFO

```mermaid
sequenceDiagram
  participant C as Client
  participant G as Envoy AI Gateway
  participant V as vLLM pod
  C->>G: POST /v1/chat/completions, model, prompt
  G->>V: send to the pool of the model
  V->>V: prefill: read the whole prompt
  V-->>C: first token (TTFT)
  V-->>C: thinking tokens
  V-->>C: first answer token (TTFO)
  V-->>C: rest of the answer
```

TTFT ends at the first token. TTFO ends at the first token of the answer, after the thinking tokens. With thinking off, the two are equal. [The concepts doc](concepts.md) shows what each rung changes in this path.

### When the load grows: scale from zero (Phase 12)

![Warm start and cold start of a request](diagrams/start-paths.svg)

![KEDA scales the pods and Karpenter scales the nodes: from zero, out and in](diagrams/keda-scaling.svg)

```mermaid
sequenceDiagram
  participant C as Client
  participant P as Endpoint picker
  participant A as KEDA
  participant K as Karpenter
  participant V as New vLLM pod
  C->>P: request, through the NLB and Envoy
  P->>P: no free pod: hold the request in the queue
  P-->>A: queue size, through Prometheus
  A->>V: set replicas (Pending)
  K->>V: start a spot GPU node of the right type
  V->>V: pull the image, load the weights from S3
  V-->>P: pod ready
  P-->>C: request goes to the pod, first token
```

KEDA scales the pods and Karpenter scales the nodes. The two never call each other ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)). The first request after an idle period waits for the full bring-up, so each hop must wait longer than the bring-up ([the network doc](network.md#a-request-while-the-pool-is-at-zero)). The bring-up work (SOCI, weights from S3) makes this time shorter. During the ladder, the pod count is fixed in Git.

### While a load test runs: the metrics

```mermaid
flowchart LR
  v["vLLM pods: /metrics, server TTFT"] --> p["Prometheus"]
  l["Load client on your laptop: client TTFT and TTFO"] -->|"remote write, kubectl port-forward"| p
  p --> g["Grafana dashboard"]
  g --> y["Your browser, through kubectl port-forward"]
```

Prometheus scrapes the vLLM pods. The load client pushes its numbers to Prometheus, because Prometheus cannot reach your laptop. Grafana shows the server and the client numbers side by side ([ADR 0007](adr/0007-prometheus-and-grafana-in-the-cluster.md)). The client numbers hold the internet round trip, so each run also records the network floor.

### Two models behind one URL (Phase 12)

```mermaid
flowchart LR
  c["Client: model = 27B or 9B"] --> g["Envoy AI Gateway"]
  g -->|"Qwen3.8-27B-FP8"| a["Pool A: vLLM on g6e (L40S)"]
  g -->|"Qwen3.5-9B"| b["Pool B: vLLM on g6 (L4)"]
  a --> k["Karpenter adds the right GPU node"]
  b --> k
```

Each pool has its own pods and its own GPU type. KEDA scales each pool on its own, from zero.

## Lifetimes

- **S3 bucket, ECR, budget**: the whole project.
- **VPC, EKS, nodes, Flux, ACK resources**: one day. `just down` deletes them.
- **A GPU node**: while a pod needs it. Karpenter deletes an empty node.
- **The weights in S3**: the whole project. The copy Job runs one time.
- **Prometheus data**: one day. The ladder numbers go into the write-up.

## Why the design looks like this

- **One model and one GPU type for the ladder**: the rows stay comparable ([ADR 0001](adr/0001-one-27b-model-on-l40s-for-every-rung.md)).
- **Karpenter only**: the node type follows the pod ([ADR 0002](adr/0002-karpenter-is-the-only-node-autoscaler.md)).
- **KEDA from zero, after the ladder**: no GPU node runs while a pool is idle, and the ladder keeps fixed pod counts ([ADR 0011](adr/0011-keda-scales-vllm-from-zero-on-the-epp-queue.md)).
- **Delete each day**: an idle cluster costs money each hour ([ADR 0003](adr/0003-daily-destroy-with-a-persistent-s3-bucket-and-ecr.md)).
- **Private nodes, a NAT gateway in each AZ, an S3 endpoint, a private EKS API**: safe and low cost ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
- **The load test from your laptop**: it measures what a user feels, on the path of OpenCode ([ADR 0012](adr/0012-the-load-client-runs-on-your-laptop-through-the-nlb.md)).
- **Thin Terraform, then Flux and ACK**: you learn GitOps for the AWS resources too ([ADR 0005](adr/0005-thin-terraform-then-flux-and-ack.md)).
- **API keys in Secrets Manager, your IP only in Terraform**: the repo is public ([ADR 0016](adr/0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- **Names from the project and the region code**: one form of the region, and a check finds each wrong name ([ADR 0017](adr/0017-names-from-the-project-and-the-region-code.md)).
- **The values in Terraform roots and Kustomize overlays**: the standard workflow of both tools. A PR diff shows the real values ([#736](https://github.com/raghav19/engineersdaybook/issues/736)).
- **Local paths to the modules, promotion by commit**: the monorepo model of the HashiCorp docs, with no tags to keep ([#736](https://github.com/raghav19/engineersdaybook/issues/736)).
- **One commit for each rung**: each row of the ladder has its own Git state ([ADR 0006](adr/0006-one-commit-for-each-rung.md)).
- **Prometheus and Grafana in the cluster**: no extra service charge ([ADR 0007](adr/0007-prometheus-and-grafana-in-the-cluster.md)).
- **A second model after the ladder**: proves one URL for many models, without a change to the ladder ([ADR 0008](adr/0008-a-second-model-after-the-ladder.md)).
- **NLB, then the gateway**: one L7 hop, and the security policy is in Git. The same manifests work on another cloud ([ADR 0013](adr/0013-private-vpc-a-nat-in-each-az-and-an-nlb-in-front-of-the-gateway.md)).
- **Envoy AI Gateway with the Coraza Wasm filter**: LLM routing, token limits and a WAF from upstream projects. No license and no custom code ([ADR 0010](adr/0010-envoy-ai-gateway-with-the-coraza-wasm-waf.md)).
- **No EFA and no ENA Express**: each model runs inside one node, so no traffic between GPU nodes needs a fast link.

## The names

The project words are in [`CONTEXT.md`](../CONTEXT.md). The inference terms and their math are in [the glossary](glossary.md).

## Where each part is in the repo

Planned paths ([#736](https://github.com/raghav19/engineersdaybook/issues/736)). The folder name of a root is the component name.

```text
code/gpu-inference/
├── justfile                         up, down
├── modules/<group>/<block>/         Terraform building blocks and the defaults of all environments
│   └── storage/s3/                  one S3 bucket: the state bucket, later the weights bucket
├── accounts/<account>/
│   ├── backend.s3.tfbackend         the state bucket of the account
│   ├── bootstrap/                   one root for each account: the state bucket
│   └── envs/<env>/<region>/
│       └── <component>/             one root: a module block with the values
├── kubernetes/
│   ├── addons/<name>/               Kustomize: ack, karpenter-aws, karpenter, keda, envoy-gateway, …
│   │   └── base/, envs/<env>/<region>/
│   └── apps/vllm/                   Kustomize: each rung is an overlay
├── clusters/<env>-<region>/         the FluxInstance, path ./envs/<env>/<region>
├── sync/<env>-<region>/             the stacks that stack-composer writes: tag and digest of each artifact
├── lib/workflow/                    the shared recipes that each root justfile imports
└── tools/                           stack-composer, platform-pipeline (from part 3)
```

- `.github/workflows/`: build the tools, build and publish the changed components, `up` and `down`.
- The diagram source: [`diagrams/gpu-inference.drawio`](diagrams/gpu-inference.drawio), pages `architecture`, `gitops-flow`, `start-paths` and `keda-scaling`.

## What comes next

Read [the plan](plan.md) for the build, one day at a time.
