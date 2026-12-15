# Layers and names for a multi-region configuration of Terraform and Flux

Question: Which layouts and names do Atmos, Terragrunt, Google, AWS, Flux, Kapitan and kpt use for a configuration hierarchy? The hierarchy drives Terraform and Flux. How do they merge global, region and environment values? Which layout and names fit the GPU inference lab (`code/gpu-inference/`), with flat YAML values, no templates and pinned artifacts?

Source: the docs and examples in the repos `cloudposse/atmos`, `cloudposse/docs`, `gruntwork-io/terragrunt`, `gruntwork-io/terragrunt-infrastructure-live-example`, `gruntwork-io/terragrunt-infrastructure-live-stacks-example`, `GoogleCloudPlatform/cloud-foundation-fabric`, `terraform-google-modules/terraform-example-foundation`, `aws-ia/terraform-aws-control_tower_account_factory`, `fluxcd/flux2-kustomize-helm-example`, `fluxcd/flux2-multi-tenancy`, `controlplaneio-fluxcd/flux-operator`, `controlplaneio-fluxcd/d2-fleet`, `controlplaneio-fluxcd/d2-infra`, `kapicorp/kapitan`, `kptdev/kpt` and `hashicorp/terraform`, all cloned on 2026-12-10. Three AWS pages and one Flux page, fetched on 2026-12-10.

Related: [github-oidc-aws-trust-claims](github-oidc-aws-trust-claims.md): the trust of the CI role of `account`. The owner moved that role out of Phase 1.

Related: [flux-app-of-apps-equivalent](flux-app-of-apps-equivalent.md): it has the `flux2-multi-tenancy`, `d1-fleet` and `ResourceSet` facts. This note adds the `d2-fleet` runtime values and the `ExternalArtifact` split of `flux2-kustomize-helm-example`.

Related: [rendered-manifest-pattern](rendered-manifest-pattern.md): it describes `config-builder` and `value-injector` of part 3. This note proposes them for the GPU lab, with the placement as a list.

Related: [ephemeral-env-platform-gaps](ephemeral-env-platform-gaps.md): its "Central config" item asks the same question for `code/ephemeral-env`.
Related: [gateway-api-keys-and-client-ip-sources](gateway-api-keys-and-client-ip-sources.md): the API keys and the client IP stay out of `config/`.
Related: [terraform-module-versioning-monorepo](terraform-module-versioning-monorepo.md): it agrees with the pin rule of section 9.4 (an exact version or a commit SHA for each module). It compares local paths, Git tags, branches and registries for the module source, and how module code moves between environments.

Research date: 2026-12-10.

Evidence tags: [src] a doc page, README, example or source file in a GitHub repo at the commit below that I opened. [docs] a web page that I fetched. [repo] a file in this repo, on the branch `gpu-inference/final-design` at `b9588ed`. [inference] my conclusion from the facts above it. [unverified] I opened no primary source for it.

Versions read (the prefix stands for `https://github.com/<repo>/blob/<commit>/`):

- AT: `cloudposse/atmos` at `2c62fab63d90` (2026-12-09). The docs are in `website/docs/`.
- CPD: `cloudposse/docs` at `fdf4e4428939`.
- TG: `gruntwork-io/terragrunt` at `6c48c74eb781` (2026-12-09). The docs are in `docs/src/content/docs/`.
- TGL: `gruntwork-io/terragrunt-infrastructure-live-example` at `d106b47ad1e2`.
- TGS: `gruntwork-io/terragrunt-infrastructure-live-stacks-example` at `753aa3b43fd3`.
- FAB: `GoogleCloudPlatform/cloud-foundation-fabric` at `a46434b6b3d8` (2026-12-10).
- TEF: `terraform-google-modules/terraform-example-foundation` at `25a864d6f6f5`.
- AFT: `aws-ia/terraform-aws-control_tower_account_factory` at `0118d66c9404`.
- FKH: `fluxcd/flux2-kustomize-helm-example` at `4f1a5b1051b4`.
- FO: `controlplaneio-fluxcd/flux-operator` at `532dbb923b47`.
- D2F: `controlplaneio-fluxcd/d2-fleet` at `42528a7bac1e`. D2I: `controlplaneio-fluxcd/d2-infra` at `7ac7c01ceb57`.
- KAP: `kapicorp/kapitan` at `75a47ad348f6`. KPT: `kptdev/kpt` at `be2bb9213af8`.
- TF: `hashicorp/terraform` at `ff79b3b490ca` (2026-12-08).

Blocked hosts: `developer.hashicorp.com` ("proxy refused the connection"). I read the Terraform source in its place. I did not try `atmos.tools`, `docs.cloudposse.com` or `terragrunt.gruntwork.io`, because their repos hold the same doc files.

## Short answer

- All sources keep two things apart. The **scope** is where a value applies (global, account, region, environment, cluster). The **layer** or **stage** is one unit of deploy with its own state (network, cluster, and so on). The rejected draft mixed a third thing, the **lifetime**, into the layer names.
- `persistent` names a lifetime, not a content. It also mixes two scopes: the budget and the GitHub OIDC provider are one per account, but S3 and ECR are one per region. [inference]
- `foundation` has three different meanings in the sources. At Cloud Posse it is accounts, identity and network. At Google it is a whole organization setup. In this repo it is VPC, EKS and Flux. [src] [repo]
- The common, clear names are `bootstrap` (state and CI identity), `network`, `cluster` or `eks`, `infrastructure` with `controllers` and `configs` (Flux), and `apps`. The global scope is `_global` (Terragrunt), `global-region` with the code `gbl` (Cloud Posse) or `shared` (Google). [src]
- No source merges values with plain files only. Atmos, Terragrunt and Kapitan merge and also have templates. Terraform itself merges only whole variables, last file wins. Kustomize patches and part 3's `config-builder` come closest to "flat values, no templates". [src] [inference]
- Recommendation: Terraform roots `account`, `artifacts`, `network` and `cluster`. Flux groups `infrastructure/controllers`, `infrastructure/configs` and `apps`. Value levels `defaults`, `envs/<env>` and `regions/<region>`, chosen by an ordered `placement` list in each leaf file. Details and the options table are in section 9.

## 1. Cloud Posse Atmos

The parts:

- A **component** is the code: a Terraform root module in `components/terraform/<name>`, or a Helm, Helmfile, Kubernetes or Kustomize component. [src] AT `website/docs/components/`
- A **stack** is YAML that sets the values of components for one deploy target. A stack file can `import` other files. "Each import is deep-merged on top of previous imports." [src] AT `website/docs/stacks/imports.mdx:11`
- Lists do not merge by default. `settings.list_merge_strategy` is `replace` by default. `append` and `merge` are the other choices. [src] AT `website/docs/cli/configuration/settings/settings.mdx:96-110`
- The **catalog** (`stacks/catalog/<component>/defaults.yaml`) holds the defaults of each component, in a tree that mirrors `components/terraform`. [src] AT `website/docs/design-patterns/component-catalog/index.mdx`
- A **mixin** is a fragment for one dimension, for example `stacks/mixins/region/us-east-2.yaml` (region name, short code, AZs) or `mixins/stage/prod.yaml`. A stack imports the mixins it needs. [src] AT `website/docs/design-patterns/component-catalog/mixins.mdx`
- `_defaults.yaml` at each folder level holds the defaults of that level. The docs say it is "a convention, not an Atmos feature". Each one must import the level above it. [src] AT `website/docs/design-patterns/stack-organization/organizational-hierarchy-configuration.mdx`

Layout of the organizational pattern [src] (same file):

```text
stacks/
  catalog/vpc/defaults.yaml
  catalog/eks/defaults.yaml
  orgs/acme/_defaults.yaml            # namespace
  orgs/acme/plat/_defaults.yaml       # tenant (OU)
  orgs/acme/plat/dev/_defaults.yaml   # stage (account)
  orgs/acme/plat/dev/network.yaml     # one file for each layer
  orgs/acme/plat/dev/data.yaml
components/terraform/{vpc,rds,eks}
```

The Cloud Posse reference architecture adds a region folder under each account. It uses `global-region/` for resources with no region: `stacks/orgs/acme/core/foobar/global-region/baseline.yaml`, `.../global-region/identity.yaml` and `.../us-east-1/baseline.yaml`. [src] CPD `docs/layers/accounts/tutorials/how-to-create-and-setup-aws-accounts.mdx:110,136,173`. Other layer files in its docs are `network.yaml`, `data.yaml` and `eks.yaml`. [src] CPD `docs/components/library/aws/tgw/README.md:122`, `docs/layers/data/tutorials/how-to-migrate-rds-snapshots.mdx:132`

Stack names:

- `name_template: "{{ .vars.tenant }}-{{ .vars.environment }}-{{ .vars.stage }}"` gives `acme-ue1-prod`. This follows `terraform-null-label`. [src] AT `website/docs/stacks/name.mdx`
- `environment` is a short region code (`ue2` for `us-east-2`). [src] AT `website/docs/design-patterns/stack-organization/multi-region-configuration.mdx`. The code for the global region is `gbl`, as in the stack `core-gbl-root`. [src] CPD `docs/layers/accounts/faq.mdx:72`
- The two OUs in the examples are `core` and `plat`. [src] AT `organizational-hierarchy-configuration.mdx`

Layers: the "Layered Stack Configuration" pattern names `network` (VPC, subnets, NAT), `security`, `data`, `compute` (EKS, ECS) and `observability`. [src] AT `website/docs/design-patterns/stack-organization/layered-stack-configuration.mdx`. The Cloud Posse docs group them as "Foundation" (accounts, identity, network, DNS) and "Platform" (EKS or ECS, CI runners). [src] CPD `docs/layers/foundation.mdx`, `docs/layers/platform.mdx`

Kubernetes: a `kubernetes` component with `provider: kustomize` renders a Kustomize folder. The examples choose the overlay with a Go template, `overlays/{{ .vars.overlay }}`. Atmos can commit the rendered manifests to a Git repo or open a PR for Argo CD or Flux. [src] AT `website/docs/stacks/components/kubernetes.mdx:76-78,195-240`, `examples/kustomize/stacks/catalog/demo.yaml`. I found no OCI push target. [inference]

Fit: Atmos is the closest match for "global, then region, then environment" with one YAML model for Terraform and Kubernetes. It uses deep merge of maps, not flat values, and Go templates are normal in its stacks. [inference]

## 2. Terragrunt

Classic live repo (now deprecated): `root.hcl` at the top, then `<account>/account.hcl`, `<account>/<region>/region.hcl`, `<account>/<region>/<env>/env.hcl` and one folder for each unit. `root.hcl` reads the three files with `read_terragrunt_config(find_in_parent_folders(...))` and sets the provider and the S3 backend. The state bucket name has the account name and the region. [src] TGL `root.hcl`, file tree. The README marks the repo as deprecated "in favor of" the stacks example. [src] TGL `README.md`

Shared component settings were in `_envcommon/<unit>.hcl`. The migration guide says `_envcommon` "is no longer needed" and "is no longer recommended as a best practice". [src] TGS `docs/migration-guide.md:158-160`

Explicit stacks: `<account>/<region>/<stack>/terragrunt.stack.hcl` holds `unit` blocks. Each unit has a `source` in a catalog repo, a `path` and `values`. Dependencies are in `autoinclude` blocks. [src] TGS `non-prod/us-east-1/stateful-lambda-service/terragrunt.stack.hcl`. The docs list "Generation Overhead" and harder debugging as limits of explicit stacks. [src] TG `03-features/02-stacks/03-explicit.mdx:176-188`

Once-per-account resources: the Terragrunt Scale guide puts them in `account-name/_global/bootstrap/terragrunt.stack.hcl`, next to `_global/region.hcl`. The bootstrap stack creates the OIDC provider and the `pipelines-plan` and `pipelines-apply` IAM roles. [src] TG `02-guides/02-continuous-integration-with-terragrunt/03-terragrunt-scale.mdx:116-125,198`

Reason for the split: "Terragrunt was born out of a need to reduce the blast radii of infrastructure changes." [src] TG `01-getting-started/04-terminology.mdx:142`

## 3. Google FAST and the example foundation

FAST (current):

- Stages are separate Terraform roots: `0-org-setup`, `1-vpcsc`, `2-networking`, `2-security`, `2-project-factory`, `3-secops-dev`. [src] FAB `fast/stages/README.md`
- `0-org-setup` replaces the old bootstrap and resource management stages. Its `classic` dataset "replicates legacy bootstrap and resource management stages". [src] FAB `fast/stages/0-org-setup/README.md:48,348`
- Reasons for the boundaries: "stages are modeled around the security boundaries that typically appear in mature organizations". Each stage is a contract with defined inputs and outputs. [src] FAB `fast/README.md:15-17`. Data flows forward only: "no stage needs to depend on outputs generated further down the chain". [src] FAB `fast/stages/README.md`
- Data between stages: each stage writes output files (a provider file and a `.auto.tfvars` file) to a bucket and to a local path. The next stage links them in. [src] FAB `fast/stages/0-org-setup/README.md:269-330`
- The configuration of stage 0 is YAML in `datasets/<name>/` (`defaults.yaml`, `organization/`, `folders/`, `projects/`). [src] FAB `fast/stages/0-org-setup/datasets/classic/`

Example foundation:

- Roots: `0-bootstrap`, `1-org`, `2-environments`, `3-networks-svpc` or `3-networks-hub-and-spoke`, `4-projects`, `5-app-infra`. "Each of these Terraform projects are to be layered on top of each other, and run in the following order." [src] TEF `README.md:22-29`
- `0-bootstrap` holds the state bucket and the Terraform service accounts. [src] TEF `README.md:29-40`
- Each stage has `envs/shared`, `envs/development`, `envs/nonproduction` and `envs/production`. `shared` holds the parts that all environments use. [src] TEF `3-networks-svpc/envs/`
- Overrides are plain tfvars files. `envs/production/` has symbolic links to `../../common.auto.tfvars` and `../../production.auto.tfvars`. [src] TEF `3-networks-svpc/envs/production/`

Terraform loads `terraform.tfvars`, then `terraform.tfvars.json`, then each `*.auto.tfvars` and `*.auto.tfvars.json` in name order, then each `-var` and `-var-file` in command order. A later value replaces the earlier value of the same variable with `maps.Copy`. A map variable does not merge. [src] TF `internal/command/arguments/vars.go:108-170`. A name in a file that no `variable` block declares gives a warning, not an error. On the command line it gives an error. [src] TF `internal/backend/backendrun/unparsed_value.go:42-72`

## 4. AWS

- Prescriptive Guidance, code structure: keep "values that every environment shares in `terraform.tfvars` at the repository root, and the rest in `envs/<environment>/terraform.tfvars`". Split a large design "into nested modules that match parts of the architecture, such as the network or the data tier". Commit `.terraform.lock.hcl` in each root. Pin a registry module to an exact version, or a Git module to a full commit SHA. [docs] https://docs.aws.amazon.com/prescriptive-guidance/latest/terraform-aws-provider-best-practices/structure.html
- The same page says: in AWS provider 6.x, most resources accept a `region` argument, so one provider can manage several regions of one account. Use `allowed_account_ids`. [docs]
- Prescriptive Guidance, backends: "Use distinct Terraform backends for each application environment." For the strongest isolation, put each environment in its own account, with its state bucket in that account. Do not use workspaces for this. Its example state key is `network/prod/terraform.tfstate`. [docs] https://docs.aws.amazon.com/prescriptive-guidance/latest/terraform-aws-provider-best-practices/backend.html
- I found no AWS page with a folder tree of separate roots for each account, region and layer. [docs] (search on docs.aws.amazon.com)
- The multi-account whitepaper names the foundational OUs **Security** and **Infrastructure** ("core infrastructure and networking services ... shared across the organization"), the application OU **Workloads**, and **Sandbox**, **Deployments** and others. [docs] https://docs.aws.amazon.com/whitepapers/latest/organizing-your-aws-environment/recommended-ous-and-accounts.html
- AFT uses four repos: `aft-account-request`, `aft-global-customizations` (all accounts), `aft-account-customizations` (one folder for each named customization) and `aft-account-provisioning-customizations`. The provider and backend files of these repos are Jinja templates (`aft-providers.jinja`, `backend.jinja`). [src] AFT `sources/aft-customizations-repos/`

## 5. Flux

`flux2-kustomize-helm-example`:

- Folders: `clusters/<cluster>/`, `infrastructure/controllers/` ("Helm release definitions for Kubernetes controllers"), `infrastructure/configs/` ("Kubernetes custom resources such as cert issuers and networks policies"), `apps/base/` and `apps/<env>/`. [src] FKH `README.md:161-164`, file tree
- `infra-configs` has `dependsOn: infra-controllers`. [src] FKH `clusters/staging/infrastructure.yaml`
- The cluster value goes in with `.spec.patches` in the cluster `Kustomization`, not with `postBuild`. [src] FKH `clusters/staging/infrastructure.yaml`
- An `ArtifactGenerator` (`source.extensions.fluxcd.io/v1beta1`) splits the Git repo into the `ExternalArtifact` objects `infrastructure` and `apps`. [src] FKH `clusters/staging/artifacts.yaml`

`flux2-multi-tenancy` uses `clusters/`, `policies/{base,staging,production}` and `tenants/{base,staging,production}`. [src] file tree at `16752eb2929f`. The older note has its reconciliation order.

`d2-fleet` and `d2-infra` (the Flux Operator reference for many clusters):

- `d2-fleet` has `clusters/<cluster>/flux-system/runtime-info.yaml`. It is a ConfigMap `flux-runtime-info` with flat keys such as `ENVIRONMENT: production`, `CLUSTER_NAME: prod-eu-1` and `ARTIFACT_TAG`. [src] D2F `clusters/prod-eu/flux-system/runtime-info.yaml`
- `tenants/infra.yaml` is a `ResourceSet`. It uses `<< inputs.tenant >>` in its templates and `postBuild.substituteFrom` for `${ENVIRONMENT}`. It pulls `oci://ghcr.io/controlplaneio-fluxcd/d2-infra/<< inputs.tenant >>`. [src] D2F `tenants/infra.yaml:19-125`
- `d2-infra` has `components/<name>/controllers/{base,staging,production}` and `components/<name>/configs/{base,staging,production}`. [src] D2I file tree

Templates in Flux:

- `postBuild` substitution replaces `${var}` after `kustomize build`. "All the undefined variables in the format `${var}` will be substituted with an empty string." [docs] https://fluxcd.io/flux/components/kustomize/kustomizations/
- A `ResourceSet` generates objects "based on a matrix of input values and a set of templated resources", with `<< inputs.x | quote >>`. [src] FO `docs/api/v1/resourceset.md:9,43-62`
- Both are templates. Only `.spec.patches` and Kustomize itself are template free. [inference]

## 6. Kapitan and kpt

- Kapitan: the inventory has `classes/` (shared fragments) and `targets/` (one file for each deploy target). Each file has a `classes:` list and `parameters:`. Classes merge in list order. The docs warn: "Override order depends on class names" when a wildcard expands. Values can refer to other values with `${...}`, and the inventory feeds template engines (Jinja, Jsonnet, Kadet). [src] KAP `docs/pages/inventory/introduction.md`, `docs/pages/inventory/classes.md:95-130`
- kpt: the `apply-setters` function sets fields that carry a `# kpt-set: ${name}` comment. The kpt book lists the limits of parameters. A sub-package must surface its setters to the parent. Users still edit the YAML outside the setters. [src] KPT `documentation/content/en/book/07-effective-customizations/_index.md:26-90,180-220`
- Compared to this repo: the Kapitan target is the same idea as part 3's `cluster.yaml` with `placement`. The kpt setter is the same idea as part 3's `setters.yaml`. kpt keeps the mark in the manifest, and part 3 keeps it in a side file. [inference]

## 7. Names in the sources

| What it holds | Names in the sources | Common and clear? |
|---|---|---|
| Long-lived, once per account: state, CI identity, account settings | `_global/bootstrap` (Terragrunt), `0-bootstrap` (Google example), `0-org-setup` (FAST, was bootstrap and resman), `global-region/baseline.yaml` and `identity.yaml` with code `gbl` (Cloud Posse), `aft-global-customizations` (AWS), Security and Infrastructure OUs (AWS) | `bootstrap` is common for state plus CI identity. `baseline` is Cloud Posse only. `global` or `gbl` marks the scope, not the content. |
| Network of one region | `network` (Atmos layer, Cloud Posse `network.yaml`), `2-networking` (FAST), `3-networks-svpc` (Google example) | `network` is common and clear. |
| The cluster | `eks.yaml` (Cloud Posse), `compute` (Atmos layer), "Platform" (Cloud Posse group with EKS or ECS) | `cluster` or `eks` is clear. `compute` and `platform` are wider. |
| Services in the cluster | `infrastructure/controllers` and `infrastructure/configs` (Flux), `infra` tenant (D2), `infra/<group>` (part 3) | `infrastructure` (or `infra`) with `controllers` and `configs` is the Flux norm. |
| Workloads | `apps` (Flux), `tenants` (Flux multi-tenancy, D2), `5-app-infra` (Google example), Workloads OU (AWS) | `apps` is common. `workloads` is the AWS word. |
| Shared between environments | `envs/shared` and `common.auto.tfvars` (Google example), `_envcommon` (Terragrunt, retired), `catalog` and `mixins` (Atmos), `classes` (Kapitan), `base` (Kustomize) | `defaults`, `common` and `shared` are all used. |
| Global defaults file | `_defaults.yaml` (Atmos convention), `defaults.yaml` (FAST dataset), `root.hcl` (Terragrunt), `terraform.tfvars` at the root (AWS) | `defaults` is clear. |
| `foundation` | Accounts, identity, network and DNS (Cloud Posse), a whole Google organization (both Google repos), VPC, EKS and Flux (this repo, `CONTEXT.md`) | Not clear. Three meanings. |
| `persistent` | No source uses it as a layer name. | No. |

Sources: the sections above. The `CONTEXT.md` meaning is [repo] `code/gpu-inference/CONTEXT.md:51-63`.

## 8. What the GPU lab has now

- ADR 0003: the persistent stack holds one S3 bucket (weights and the state of the daily stack), the budget and ECR. It is a separate root with local state. [repo] `docs/adr/0003-daily-destroy-with-a-persistent-s3-bucket-and-ecr.md`
- ADR 0005: Terraform builds VPC, EKS, the system nodes, the core add-ons, the ACK IAM roles, the Flux Operator and the FluxInstance. Flux applies six ordered steps from an OCI artifact. [repo] `docs/adr/0005-thin-terraform-then-flux-and-ack.md`
- ADR 0014: the AMI bot role (GitHub OIDC, `ssm:GetParameter` only) is in the persistent stack. [repo] `docs/adr/0014-al2023-nvidia-ami-pinned-and-updated-by-a-bot.md:15`
- The S3 gateway endpoint works only for a bucket in the same region. [repo] `docs/plan.md:275`. So a second region needs its own weights bucket. [inference]
- Part 3: `config-builder` reads `config/*.yaml`, then each folder down the `placement` path. A lower level wins. The same name twice in one level is an error. A value is plain, never a map or a list. A name that no `setters.yaml` lists is an error. [repo] `code/mcp-sandbox/part-3-mcp-guardrails/tools/config-builder/config_builder.py:1-20`. The placement is a path string, `cloud/k3s`, in `clusters/k3s/cluster.yaml`. [repo]
- The Ansible example keeps one file for each component in each level (`eks.yaml`, `db.yaml`, `feature_flags.yaml`), and links shared levels with symbolic links. [repo] `code/configuration-heirarchies/README.md`

## 9. Recommendation for the lab (not a decision)

### 9.1 Three naming rules

1. A Terraform root or a Flux group has the name of what it holds: `network`, `cluster`.
2. A config level has the name of where its values apply: `defaults`, `envs/lab`, `regions/us-east-1`.
3. A lifetime is not a name. The `just` recipe sets it: `just up` applies `network` and `cluster`, `just down` destroys them. ADR 0003 can keep the words "daily" and "kept" as glossary terms. [inference]

### 9.2 Folder tree

```text
code/gpu-inference/
  config/                      # values only: flat `name: value` in YAML
    defaults/                  # every account, region and cluster
      versions.yaml            # charts, images, AMI, modules, providers
      account.yaml  artifacts.yaml  network.yaml
      cluster.yaml  infrastructure.yaml  apps.yaml
    envs/                      # later: one folder for each environment
      lab/                     # same file names, only the overrides
    regions/
      us-east-1/
        region.yaml            # aws_region, AZ IDs
        cluster.yaml           # GPU types that this region offers
  accounts/
    lab/account.yaml           # leaf: placement list, account ID, home region
  clusters/
    lab-us-east-1/
      cluster.yaml             # leaf: placement list, cluster_name, vpc_cidr
      flux-instance.yaml       # as part 3 clusters/k3s/
      sync/                    # Kustomizations that pin each OCI digest
  terraform/
    account/                   # once per account, kept
    artifacts/                 # once per region, kept
    network/                   # once per cluster, daily
    cluster/                   # once per cluster, daily
  kubernetes/
    infrastructure/
      controllers/             # ack, karpenter, keda, envoy-gateway, ...
      configs/                 # aws-resources, nodepools, gateway-policies
    apps/
      vllm/base/  vllm/overlays/rung-N/
```

Why each name:

- `account`: GitHub OIDC provider, AMI bot role, budget. One per AWS account is the only thing they share. Terragrunt calls this `_global/bootstrap`, and Cloud Posse puts it in `global-region`. Use `bootstrap` in its place if the root holds only the state bucket and CI identity. [src] [inference]
- `artifacts`: the weights bucket and the ECR repos of one region. Both hold build outputs, and both stay. `storage` is the alternative, if `artifacts` clashes with "the OCI artifact" in the design doc. [inference]
- `network`: VPC, subnets, NAT, S3 endpoint. Every source uses this name. [src]
- `cluster`: EKS, system nodes, core add-ons, ACK IAM roles, Flux Operator, FluxInstance. This is the "foundation" of `CONTEXT.md` without the network. [repo] [inference]
- `infrastructure/controllers`, `infrastructure/configs`, `apps`: the Flux example names. [src]
- `kubernetes/`: names the format, as `terraform/` does. `platform/` is the alternative, because `CONTEXT.md` defines "Platform" as all that Flux applies. Cloud Posse uses "Platform" for the EKS layer, so the word has two meanings. [src] [repo]

Note on ADR 0005 order: the six steps cross the folders. ACK resources (a config) come before Karpenter (a controller). So each step stays its own Flux `Kustomization` with its own `dependsOn`. The folders only group the files. [inference]

### 9.3 How the values merge

1. A leaf file (`clusters/<name>/cluster.yaml` or `accounts/<name>/account.yaml`) lists its levels in order: `placement: [defaults, envs/lab, regions/us-east-1]`. The leaf itself is the last and strongest level. This is the Atmos mixin idea in part 3's file shape. [src] [inference]
2. `config-builder` reads every `*.yaml` of each level and keeps part 3's rules. A later level wins. A file name is only for the reader. The value name must be unique. [repo]
3. For Terraform, a `just` recipe writes `terraform/<root>/<leaf>.auto.tfvars.json` with only the names that the `variables.tf` of that root declares. Terraform would only warn on an extra name, so the filter replaces part 3's "unknown name is an error" check. [src] [inference]
4. For Kubernetes, the same merged values go into the local-config object. Kustomize `replacements` copy them into the manifests in CI. The owner reports that this works. [unverified]
5. CI renders each group for each cluster and pushes `oci://ghcr.io/<owner>/gpu-inference/<cluster>/<group>`. `clusters/<name>/sync/` pins each digest, as part 3 does. [repo] [inference]
6. The `cluster` root needs the VPC ID from the `network` root. Use a data source that finds the VPC by its `Name` tag, which is `cluster_name`. FAST uses output files and Terragrunt uses `dependency` for the same job. A data source needs no extra file. [src] [inference]

D2 keeps the same flat values per cluster in `flux-runtime-info`, but it fills them in at apply time with `postBuild`. The lab fills them in at build time, so the OCI artifact shows the final values. [src] [inference]

### 9.4 Where each part goes

- The cluster: `clusters/<env>-<region>/`. The name has the environment from the start (`lab-us-east-1`). So a second environment adds a folder and renames nothing. Atmos uses short codes (`ue1`). The full region name needs no lookup table. [src] [inference]
- The VPC: one `network` state for each cluster. The common parts (subnet sizes, NAT mode) are in `config/defaults/network.yaml`. The CIDR is in the leaf. [inference]
- Once-per-account resources: the `account` root, driven by `accounts/<account>/account.yaml`. Its state stays local, as ADR 0003 says now, or goes to a state bucket in the same root. Google's `0-bootstrap` and FAST also start with local state. [repo] [src]
- State keys: `<leaf>/<root>.tfstate`, for example `lab-us-east-1/network.tfstate`. AWS recommends one state bucket for each environment, in the account of that environment. [docs]
- Pins: `config/defaults/versions.yaml` for chart, image and AMI versions. A committed `.terraform.lock.hcl` in each root for providers. An exact version or a commit SHA for each module. OCI digests in `clusters/<name>/sync/`. [docs] [repo]

### 9.5 How it grows

- A second region: add `config/regions/<r>/`, add `clusters/lab-<r>/cluster.yaml`, apply `artifacts` once for that region, copy the weights. [inference]
- An environment: add `config/envs/<e>/` and `accounts/<e>/` if it is a new account. Add `envs/<e>` to the placement of its clusters. No folder moves. [inference]
- The cost: each leaf repeats its placement list. A wrong order in one leaf gives wrong values. `config-builder` already prints the file that each value came from, so the output shows the error. [repo] [inference]

### 9.6 Which idea comes from which source

| Idea | Source |
|---|---|
| Scope levels apart from deploy units, region mixins, global code `gbl` | Atmos and Cloud Posse |
| `_global` home for once-per-account bootstrap with OIDC and CI roles | Terragrunt Scale guide |
| Stages as forward-only contracts, output files between stages | FAST |
| `common` plus `<env>` tfvars as the only override tool | Google example foundation, AWS Prescriptive Guidance |
| One state backend for each environment, pinned modules, committed lock files | AWS Prescriptive Guidance |
| `infrastructure/controllers`, `infrastructure/configs`, `apps`, patches in place of `postBuild` | `flux2-kustomize-helm-example` |
| Flat values for each cluster in one object | `d2-fleet` `flux-runtime-info` |
| Target file that lists its classes in order | Kapitan |
| Named setters, no templates | kpt, part 3 `setters.yaml` |
| Merge rules, value injection, digest pins | part 3 |

### 9.7 Options

| Option | Layout | For | Against |
|---|---|---|---|
| A. Placement list (recommended) | `config/{defaults,envs/<e>,regions/<r>}`, each leaf lists its levels | Region facts and environment values each have one home. A new environment moves no folders. Same model as Atmos mixins. | `config-builder` must accept a list in place of a path. Each leaf repeats its list. |
| B. Nested path | `config/<env>/<region>/`, placement `lab/us-east-1` (Terragrunt, Ansible, part 3 today) | No tool change. One path names the leaf. | Facts of one region repeat in each environment, or need symbolic links as in the Ansible example. |
| C. Atmos | `stacks/catalog`, `stacks/mixins`, `stacks/orgs/...`, `components/terraform` | `describe stacks`, list merge choices, stack names, vendoring, a Kustomize component. | A new tool. Deep merge, not flat values. Go templates are common. It renders to Git, not to an OCI artifact for Flux. It replaces part 3's tools. |

## Not checked

- I did not run `config-builder` with a placement list. The change is not written.
- I did not check Terraform's tfvars rules in the Terraform docs, because the proxy blocks the host. The facts come from the source code.
- I did not check the Kustomize `replacements` claim. It comes from the owner.
- I did not read the AWS "Landing Zone Accelerator" or Terraform patterns other than AFT.
- I did not check whether the AWS provider 6.x `region` argument covers EKS and VPC resources.
- I did not check the older FAST stage names (`0-bootstrap`, `1-resman`) at an old tag. The current README only says that `0-org-setup` replicates them.
