---
status: proposed
---

# Config as flat data, and one folder for each component

Terraform and Kustomize need the same values (region, cluster name, versions), and a second region must not copy code. So all values are flat YAML data in one `config/` folder, in two levels: global, then the region. One merge makes one JSON file for each region, and both tools read it. Code has no region folders and no templates. The research is in [`config-layering-terraform-flux.md`](../../../../docs/research/config-layering-terraform-flux.md).

## Decision

- **Values only in `config/`.** Each value is flat: a string, a number or a bool, never a map or a list. Each value name is in one file of a level only. A file has the name of the component that uses it.
  - Global: the files directly in `config/`, for example `config/versions.yaml`, `config/network.yaml`, `config/karpenter.yaml`.
  - Region: `config/regions/<region>/`. It holds `region.yaml` (`aws_region`, `cluster_name`, `vpc_cidr`) and only the values that differ from global.
  - `clusters/<region>/cluster.yaml` names the levels: `placement: regions/<region>`. It is outside `config/`, so the merge does not read it as a value.
- **One merge.** `just config <region>` runs `config-builder`, then `yq -o json`. The result is `build/<region>/config.json`. A region value wins over a global value, and `config-builder` prints each override with its file.
- **One folder for each component.** The folder name is the component name, the artifact name, the Flux object name and the state key.
  - `components/<name>/`: Terraform. `account`, `storage`, `network`, `cluster`. These change seldom.
  - `addons/<name>/` and `apps/<name>/`: Kustomize. Karpenter, KEDA, Envoy, vLLM and the rest. These change often, and Flux applies them.
  - The ACK resources of a component are in their own folder next to it, for example `addons/karpenter-aws/`.
- **One justfile line for each component.** A Terraform component imports `lib/workflow/terraform.just`. A Kustomize component imports `lib/workflow/workflow.just`. The recipes are in `lib/workflow/`, not in the component.
- **How a component gets its values.**
  - Terraform: `terraform apply -var-file=build/<region>/config.json`. A `variable` with no default is required. The state key is `<region>/<component>.tfstate`.
  - Kustomize: `value-injector` sets each field that the `setters.yaml` of the component lists. The value in the manifest is the default.
  - A Terraform component also has a `setters.yaml` with only its input names (`vpc_cidr: []`). So `config-builder` stops on a misspelt name for Terraform too.
- **How a component ships.**
  - Terraform: the root `justfile` runs `just up <region>`: config, then `account`, `storage`, `network` and `cluster`. `just down <region>` drains Flux in the ADR 0005 order, then destroys `cluster` and `network`.
  - Kustomize: `package-artifact`, `diff`, `publish-artifact` and `compose-stack`, as in part 3. Each component has its own OCI artifact. Its `flux/stack.yaml` holds its `dependsOn`. `stack-composer` writes the tag and digest of each artifact into `sync/<region>/`.
- **The tools are a copy of part 3.** `tools/config-builder`, `value-injector`, `stack-composer` and `platform-pipeline` come from [`part-3-mcp-guardrails/tools/`](../../../mcp-sandbox/part-3-mcp-guardrails/tools/) with no code change. Each is one binary, pushed as its own OCI artifact.
- **GitHub Actions runs the same recipes.** A push to `tools/` builds the tools. A PR builds, checks and diffs the changed components, and a merge publishes them. `up` and `down` run the root recipes.
- **Two inputs never go into `config/`**: the API keys and your IP ([ADR 0016](0016-api-keys-in-secrets-manager-and-your-ip-only-in-terraform.md)).
- **Names say what a folder holds, or where a value applies. Never how long it lives.** `just up` and `just down` set the lifetime.

## Considered options

- **Lifetime names (`persistent`, `foundation`).** No source uses `persistent`. `foundation` has three meanings (Cloud Posse, Google and `CONTEXT.md`). The old persistent stack also held two scopes. The budget and the bot role are once per account. The bucket and ECR are once per region.
- **A nested path `config/<env>/<region>/`** (Terragrunt, Ansible, part 3 today). The region values repeat in each environment.
- **Atmos.** The closest match, but it deep-merges maps, it often uses Go templates, and it renders to Git, not to OCI for Flux.
- **Kustomize `replacements` from a local-config object.** No tool is needed, but a misspelt name is silent, and the manifest holds a placeholder in place of a real default.
- **A merge in one `yq` expression.** Short, but hard to read. `config-builder` also prints the source of each value and stops on a misspelt name.
- **A tfvars file filtered to the variables of each root.** It needs a parser of `variables.tf`. Terraform accepts the full flat file, with a warning for each name that the root does not use.
- **Subfolders in `config/` (`config/addons/karpenter.yaml`).** `config-builder` reads only the files of each level, not subfolders. One file for each component gives the same grouping.

## Consequences

- A new region is one folder in `config/regions/`, one `clusters/<region>/cluster.yaml` and one `sync/<region>/`. No code changes.
- Each Terraform input name is in two places: `variables.tf` and `setters.yaml`.
- Terraform prints a warning for each config name that a root does not use. `-compact-warnings` makes the list short.
- A version such as `1.10` must have quotes, or YAML makes it the number `1.1`.
- If this ADR is accepted, other docs change:
  - ADR 0003 and ADR 0014 use "the persistent stack". It becomes `components/account` and `components/storage`.
  - ADR 0006, `CONTEXT.md` and the docs use `infra/` and `platform/` paths, and the terms foundation, platform, persistent stack and daily stack.

## Open

Each item has a recommendation. You decide.

1. **One cluster in each region.** The region folder is the last level. An environment level (`lab`, `prod`) later puts two clusters in one region. Then `placement` gets one more level, for example `envs/lab/regions/us-east-1`. Recommendation: one cluster in each region for now.
2. **`storage` or `artifacts`** for the bucket and ECR. `artifacts` can clash with "the OCI artifact". Recommendation: `storage`.
3. **Split the ADR 0003 bucket.** The Terraform state goes to a bucket in `account`, and the weights go to a bucket in `storage` in each region. The S3 gateway endpoint works only in its own region. Recommendation: split.
4. **An AWS role for `up` and `down` in GitHub Actions.** It can create and delete a VPC, EKS and IAM roles. Recommendation: GitHub OIDC, trust only `main` and a GitHub environment `lab` that needs your approval, apart from the AMI bot role. A nightly `down` stops a cluster that you forgot.
5. **Rendered charts or a HelmRelease on the cluster.** Part 3 renders each chart with `flate` in CI, so Flux applies plain manifests. Recommendation: keep the part 3 model.
