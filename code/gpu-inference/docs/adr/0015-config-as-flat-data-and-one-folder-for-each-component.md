---
status: accepted
---

# Config as flat data, one folder for each component, and up and down in GitHub Actions

> [ADR 0018](0018-values-in-terraform-roots-and-kustomize-overlays.md) replaces the values, the merge, the folders and the `account` component of this ADR. The bucket rules, `prevent_destroy`, the Kustomize artifacts, the workflows, `up`, `down`, the CI role and your IP in CI stay.

Terraform and Kustomize need the same values (region, cluster name, versions), and a second region must not copy code. So all values are flat YAML data in one `config/` folder, in two levels: global, then the region. One merge makes one JSON file for each region, and both tools read it. Code has no region folders and no templates. A GitHub Actions workflow chains the components for `up` and `down`. The research is in [`config-layering-terraform-flux.md`](../../../../docs/research/config-layering-terraform-flux.md).

## Decision

- **Values only in `config/`.** Each value is flat: a string, a number or a bool, never a list. One exception: a map of plain values, such as `tags` (`config/tags.yaml`). A lower level replaces the whole map. Each value name is in one file of a level only. A file has the name of the component that uses it.
  - Global: the files directly in `config/`, for example `config/versions.yaml`, `config/network.yaml`, `config/karpenter.yaml`.
  - Region: `config/regions/<region>/`. It holds `region.yaml` (`aws_region`, `cluster_name`, `vpc_cidr`) and only the values that differ from global.
  - One cluster in each region. `clusters/<region>/cluster.yaml` names the levels: `placement: regions/<region>`. It is outside `config/`, so the merge does not read it as a value.
- **One merge.** `just config <region>` runs `config-builder`, then `yq -o json`. The result is `build/<region>/config.json`. A region value wins over a global value, and `config-builder` prints each override with its file.
- **Two inputs never go into `config/`**: the API keys and your IP ([ADR 0016](0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- **One folder for each component.** The folder name is the component name, the artifact name, the Flux object name and the state key.
  - `components/<name>/`: Terraform. These change seldom.
  - `addons/<name>/` and `apps/<name>/`: Kustomize. Karpenter, KEDA, Envoy, vLLM and the rest. These change often, and Flux applies them.
  - The ACK resources of a component are in their own folder next to it, for example `addons/karpenter-aws/`.
- **The four Terraform components.**

  | Component | What it holds | How often | Who applies it |
  |---|---|---|---|
  | `account` | the state bucket, the budget, the GitHub OIDC provider, the CI role, the AMI bot role | once for each account, kept | you, from the host |
  | `storage` | the weights bucket, the ECR repositories, the API key secret | once for each region, kept | the `up` workflow |
  | `network` | VPC, subnets, NAT gateways, the S3 endpoint, the NLB security group, the access node | each day | `up` and `down` |
  | `cluster` | EKS, the system node, the EKS add-ons, the ACK roles, the Flux Operator, the FluxInstance | each day | `up` and `down` |

  - `account` makes the state bucket. So `just bootstrap` makes the empty bucket with the AWS CLI first. Then `account` adopts the bucket with an `import` block, and its state is in S3 from the first apply.
  - The weights bucket is in each region, because the S3 gateway endpoint works only in its own region.
  - Each resource of a kept component that holds data (a bucket, an ECR repository, a secret) has `lifecycle { prevent_destroy = true }`. So Terraform stops a plan that deletes it.
- **The bucket rules.** Both buckets: all four Block Public Access settings, "bucket owner enforced", SSE-S3 encryption at rest, a bucket policy that denies requests with `aws:SecureTransport = false`. The state bucket also has versioning. A lifecycle rule deletes each noncurrent version of a state file 90 days after a newer write. The current version never expires. Each component sets `use_lockfile = true` in its `backend "s3"` block. The state key is `<region>/<component>.tfstate`.
- **One justfile line for each component.** A Terraform component imports `lib/workflow/terraform.just`. A Kustomize component imports `lib/workflow/workflow.just`. The recipes are in `lib/workflow/`, not in the component.
- **How a component gets its values.**
  - Terraform: `terraform apply -var-file=build/<region>/config.json`. A `variable` with no default is required.
  - Kustomize: `value-injector` sets each field that the `setters.yaml` of the component lists. The value in the manifest is the default.
  - A Terraform component also has a `setters.yaml` with only its input names (`vpc_cidr: []`). So `config-builder` stops on a misspelt name for Terraform too.
- **How a Kustomize component ships.** `package-artifact`, `diff`, `publish-artifact` and `compose-stack`, as in part 3. Each component has its own OCI artifact. Its `flux/stack.yaml` holds its `dependsOn`. `stack-composer` writes the tag and digest of each artifact into `sync/<region>/`.
- **The tools come from part 3.** `value-injector`, `stack-composer` and `platform-pipeline` come from [`part-3-mcp-guardrails/tools/`](../../../mcp-sandbox/part-3-mcp-guardrails/tools/) with no code change. `tools/config-builder` is a copy for this project only: it accepts a map of plain values, and it has no component flags. Each is one binary, pushed to GHCR as its own OCI artifact.
- **The workflows.**

  | Workflow | Trigger | What it does |
  |---|---|---|
  | `tools` | a push that changes `tools/**` | builds each tool and pushes its binary to GHCR |
  | `artifacts` | a PR: build, check, diff. A merge to `main`: publish | the Kustomize recipes for each changed component, then `compose-stack` |
  | `up` | `workflow_dispatch` with a region | the chain below |
  | `down` | `workflow_dispatch`, and a schedule each night | the chain below, in reverse |

- **The `up` chain.** One job for each step. Each job `needs` the job before it, so a failed step stops the chain.
  1. `config`: pulls `config-builder` from GHCR by its pinned digest, makes `build/<region>/config.json`, and uploads it as a workflow artifact.
  2. `storage`, then `network`, then `cluster`: each job downloads the config artifact and runs `just components/<name>/tf-apply`.
  3. `flux`: through the Session Manager tunnel of ADR 0013, it waits until each Flux Kustomization of `sync/<region>/` is Ready. Flux pulls the OCI artifacts that `sync/<region>/` pins.
- **The `down` chain.** `config`, then `drain`, then `cluster` destroy, then `network` destroy. `storage` and `account` stay.
  - `drain` works through the tunnel. It suspends Flux and deletes the workloads and NodePools. It waits until no Karpenter node is left, then deletes the ACK resources and waits.
- **The CI role.** GitHub OIDC. The trust policy allows only this repo and two GitHub environments: `lab-up`, which needs your approval, and `lab-down`, which needs none, so the nightly `down` can run. The role is apart from the AMI bot role.
- **Your IP in CI.** The GitHub secret `CLIENT_IP` holds it. GitHub masks it in the logs, and the Terraform variable is `sensitive = true`. `just client-ip` updates the secret from your laptop.
- **Names say what a folder holds, or where a value applies. Never how long it lives.** `up` and `down` set the lifetime.

## Considered options

- **Lifetime names (`persistent`, `foundation`).** No source uses `persistent`. `foundation` has three meanings (Cloud Posse, Google and `CONTEXT.md`). The old persistent stack also held two scopes. The budget and the bot role are once per account. The bucket and ECR are once per region.
- **`artifacts` in place of `storage`.** It clashes with "the OCI artifact" of Flux.
- **One bucket for the state and the weights (ADR 0003 before).** A second region needs its own weights bucket, but the state of all regions belongs in one place.
- **A nested path `config/<env>/<region>/`** (Terragrunt, Ansible, part 3 today). The region values repeat in each environment.
- **Atmos.** The closest match, but it deep-merges maps, it often uses Go templates, and it renders to Git, not to OCI for Flux.
- **Kustomize `replacements` from a local-config object.** No tool is needed, but a misspelt name is silent, and the manifest holds a placeholder in place of a real default.
- **A merge in one `yq` expression.** Short, but hard to read. `config-builder` also prints the source of each value and stops on a misspelt name.
- **A tfvars file filtered to the variables of each root.** It needs a parser of `variables.tf`. Terraform accepts the full flat file, with a warning for each name that the root does not use.
- **Subfolders in `config/` (`config/addons/karpenter.yaml`).** `config-builder` reads only the files of each level, not subfolders. One file for each component gives the same grouping.
- **`up` and `down` only on the host.** No strong role in CI, but no nightly `down` that stops a cluster you forgot.
- **Your IP as a `workflow_dispatch` input.** The run page of a public repo shows the inputs.

## Consequences

- A new region is one folder in `config/regions/`, one `clusters/<region>/cluster.yaml` and one `sync/<region>/`. No code changes.
- Each Terraform input name is in two places: `variables.tf` and `setters.yaml`.
- Terraform prints a warning for each config name that a root does not use. `-compact-warnings` makes the list short.
- A version such as `1.10` must have quotes, or YAML makes it the number `1.1`.
- The CI role can create and delete a VPC, EKS and IAM roles. Its trust policy and the approval on `lab-up` are the only guards.
- The `cluster` job, the `flux` job and the `drain` job reach the private EKS API through the access node, the same as your laptop. The runner needs the Session Manager plugin.
- An environment level later puts two clusters in one region. Then `placement` gets one more level, for example `envs/lab/regions/us-east-1`.
- Open: rendered charts or a HelmRelease on the cluster (plan, open question 11).
