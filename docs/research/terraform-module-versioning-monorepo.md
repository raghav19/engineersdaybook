# How Terraform roots reference and version modules in one Git repo

Question: The reusable modules and the environment roots are in one Git repo. What do the sources recommend for the `source` of a module call? Compare four options. (1) A local relative path. (2) A Git `?ref=` to a module tag in the same repo. (3) A Git `?ref=` to a release branch. (4) A separate modules repo or a module registry. How does a change move from `dev` to `preprod` to `prod` with each option? Which option fits `code/gpu-inference/` (issue #736, open question 13)?

Source: the docs in `hashicorp/web-unified-docs`, `gruntwork-io/terragrunt` and three Gruntwork example repos, cloned on 2026-12-15. Three AWS Prescriptive Guidance pages, fetched on 2026-12-15. A third-party copy of four Google Cloud pages.

Related: [config-layering-terraform-flux](config-layering-terraform-flux.md): it covers how values merge, and it gives the AWS pin rule (exact version or commit SHA). This note covers how the roots load the module code.

Research date: 2026-12-15.

Evidence tags: [src] a doc or example file in a GitHub repo, at the commit below, that I opened. [docs] a web page that I fetched. [issue] issue #736 on 2026-12-15. [unverified] I did not read the primary source. [inference] my conclusion from the facts above it.

Versions read (the prefix stands for `https://github.com/<repo>/blob/<commit>/`):

- WUD: `hashicorp/web-unified-docs` at `45641ae02939` (2026-12-09). The Terraform pages are in `content/terraform/v1.17.x/docs/`, because the repo pins `required_version = "~> 1.17.0"`. The HCP Terraform pages are in `content/terraform-docs-common/docs/`.
- TG: `gruntwork-io/terragrunt` at `476d38a90885` (2026-12-14). The docs are in `docs/src/content/docs/`.
- TGS: `gruntwork-io/terragrunt-infrastructure-live-stacks-example` at `753aa3b43fd3`.
- TGC: `gruntwork-io/terragrunt-infrastructure-catalog-example` at `fa8660771ff8`.
- TGL: `gruntwork-io/terragrunt-infrastructure-live-example` at `d106b47ad1e2` (deprecated repo).
- AWS: Prescriptive Guidance "Best practices for using the Terraform AWS Provider", pages `structure.html`, `version.html` and `community.html`. Its document history says "Updated for Terraform 1.11 and later and AWS Provider 6.x" on October 29, 2026. [docs]
- GCP: `rochacbruno/gcd-claude-skill` at `4d79f46573a2`, files `docs-raw/terraform_best-practices_*.md`. This is a third-party copy of the "Google Cloud Dedicated" variant of the Google pages, "Last updated: 2026-12-10". It is not the primary source.

Blocked hosts: `docs.cloud.google.com`. `cloud.google.com/docs/terraform/best-practices/*` redirects there, and the proxy gives `CONNECT tunnel failed, response 403`. So each Google fact in this note is [unverified]. The proxy also blocks `developer.hashicorp.com` (see the related note). I read its source repo WUD in its place.

## Short answer

- **HashiCorp** gives two models. The ideal: "Store each module in an individual repository", and publish it to a registry. The monorepo model: one directory for each environment, and each one calls "the local modules". The `main` branch is "the source of truth for all environments", and the workspaces of one configuration "should be run in order". No HashiCorp page reviewed describes a Git tag in the same repo as a way to promote module code. [src]
- **Gruntwork** puts the modules in a separate catalog repo. Each environment pins a Git tag with `?ref=`, and you "promote a single, immutable version through each environment". [src]
- **AWS** says: use local paths "for closely related modules", and a registry or Git for modules "shared by multiple configurations". For Git, pin "a full commit SHA". [docs]
- **No source recommends a branch as a module `ref`.** Terraform accepts it. Terragrunt says that a branch can change at each run. The dependency lock file does not lock module versions. [src] [docs]
- **For the lab [inference]:** use option 1 (local paths) now, with one environment. Module code then moves by commit: CI applies one merged SHA to the environments in order. Move to option 2 only when an environment must stay on old module code for a long time. Option 2 is a module tag in the same repo, or better a commit SHA. Do not use option 3. Option 4 adds a repo or HCP Terraform, and the lab has no need for it.

## 1. Terraform language docs (HashiCorp)

Module sources, `language/modules/sources.mdx`:

- HashiCorp recommends "placing each module ... in the root of its own repository or archive file". A module in a subfolder also works. [src] WUD L59-61
- Local paths are for "factoring out portions of a configuration within a single source repository". Terraform does not install them. When the parent module changes, the local module code changes with it ("automatically updated"). [src] WUD L65-81
- A registry "has full support for module versioning". [src] WUD L94-96
- Git: "By default, Terraform will clone and use the default branch". The `ref` value can be anything that `git checkout` accepts: "branch, SHA-1 hash (short or full), or tag names". The examples are a tag (`?ref=v1.2.0`) and a full SHA. [src] WUD L242-259
- `depth=1` makes a shallow clone. With `depth`, `ref` "must specify a named branch or tag", and "raw commit IDs are not acceptable". [src] WUD L264-283
- A module in a subfolder uses `//`, before the query: `git::https://example.com/network.git//modules/vpc?ref=v1.2.0`. "Terraform will still extract the entire package to local disk". A module in the package can call another one in the same package by a local path. [src] WUD L464-487
- The page does not warn that a branch ref can change. [src]

Module block, `language/modules/configuration.mdx`:

- The `version` argument is for registry modules only. A Git module selects a version with `ref`. [src] WUD L39-57
- Since v1.15, `source` and `version` can be expressions. An input variable in them must set `const = true`, because Terraform installs modules at `init`. [src] WUD L66-75, L199-262. The v1.14 page has no `const`. [src]

Init and the lock file:

- `init` "will not change any already-installed modules". Use `-upgrade` to update them "to the latest available source code". [src] WUD `cli/commands/init.mdx` L118-121
- "At present, the dependency lock file tracks only _provider_ dependencies. Terraform does not remember version selections for remote modules". Use an exact version constraint to install the same module version each time. [src] WUD `language/files/dependency-lock.mdx` L41-45
- So with a branch ref, two machines can run different module code: one has an old clone, and one ran `init -upgrade` or a fresh `init`. Nothing in the lock file shows the difference. [inference]

Style guide, `language/style.mdx`:

- Workflow rules: "Pin your Terraform, provider, and module versions." "Store local modules at `./modules/<module_name>`." [src] L465-467
- "Pin modules to a specific major and minor version". For registry modules use `version`. "For local modules, Terraform ignores the `version` parameter." [src] L479, L502
- Local modules: "We recommend publishing your modules to a module registry ... If you cannot use a module registry, using local modules can simplify maintaining and updating your code." [src] L533
- Repository structure: "store your actual infrastructure configuration separately from your module code. Store each module in an individual repository. This lets you independently version each module". [src] L539-541
- The monorepo is "another approach": a set of local modules, called from the root. Its advantage is "a single source of truth that tracks every infrastructure change". The costs: CI "must target only the modified directories", and you lose "granular access control". [src] L545-571
- Multiple environments: "We recommend that your repository's `main` branch be the source of truth for all environments." Without HCP Terraform: "use a directory for each environment so that each one has a separate state file. The configuration in each of these directories would call the local modules". [src] L590, L614

## 2. HCP Terraform docs and the private registry (HashiCorp)

Recommended practices:

- "The workspaces that make up a configuration's environments (app1-dev, app1-stage, app1-prod) should be run in order, to ensure code is properly verified." [src] WUD `cloud-docs/recommended-practices/part3.3.mdx` L51
- "We recommend using the same repository and branch for every environment". If that is not practical yet, you can use "different branches per workspace" and promote by merge. But "one canonical branch works best." [src] same file L59
- The maturity model rates "a single code base and differing environment variables" above "different code bases per environment". [src] `part2.mdx` L78-79

Publish modules to the private registry, `cloud-docs/registry/publish-modules.mdx`:

- "You can publish modules according to VCS tags or branches." [src] L28
- A monorepo works. A **Module Tag Prefix** filters the tags, for example `app-` selects `app-v1.0.0` and publishes `v1.0.0`. A **Source Directory** field gives the path to the module. The organization option "Publish modules to your private registry from a single repository" enables this. [src] L54-65, L76-88
- Tag publishing needs semantic version tags. [src] L103-107
- Branch publishing: you select "the commit SHA that the new version will point to, and assign a new module version. You cannot re-use an existing module version." So a branch-published module is still an immutable version. [src] L109-140
- Module tests work only with branch publishing, and not when the single-repository option is on. [src] L113-115
- Other registry features: environment tags on a version (the HCP Terraform standard plan), and deprecate or revoke a version. [src] `cloud-docs/registry/manage/tags.mdx` L37, L71-89, and `manage/module-versions.mdx` L13-33

Public registry, `registry/modules/publish.mdx`: a public GitHub repo named `terraform-<PROVIDER>-<NAME>`, the standard module structure, and `x.y.z` tags. [src] L30-53. So it takes one module for each repo, not a subfolder of a monorepo. [inference]

Well-Architected Framework, `well-architected-framework/.../define/modules.mdx`: a root calls modules "using relative paths like `source = "./modules/web-server"`". For versions: semantic versioning, "Tag releases", and "Pin module versions in production environments". [src] L204, L220-224

## 3. AWS Prescriptive Guidance

- Structure, "Use recommended module sources": "Use local paths for closely related modules". Use a registry or a VCS provider for modules that multiple configurations share. [docs] `structure.html`
- The same section compares three choices. Public registry with an exact `version`: "the publisher controls what a version number points to". Also, "the dependency lock file covers providers, not modules". Git with "a full commit SHA", and the release in a comment: "The code that runs is always the code that you reviewed". The cost: "Terraform downloads the whole repository". HCP private registry: "you depend on HCP Terraform or Terraform Enterprise for every `terraform init`". [docs]
- Structure, `modules/`: "Call nested modules with relative paths, such as ./modules/network, so that Terraform loads them from the same repository instead of downloading them." [docs]
- Structure, reusable modules: "If you expect a module to be reused by many configurations, place it in its own version control repository." [docs]
- Community modules: "Pin each module to an exact version ... For tighter supply chain control, pin a commit SHA". [docs] `community.html`
- Version management: "Upgrade minor versions in non-production environments first". This is about the provider. No AWS page that I read describes how module code moves between environments. [docs] `version.html`

## 4. Gruntwork and Terragrunt

- Terragrunt units use "immutable OpenTofu/Terraform modules". "As a best practice", a module "should be versioned, and the version of that module should be immutable." [src] TG `03-features/01-units/index.mdx` L55
- The modules are "in a single repo, called, for example, `modules`". The environments are "In a separate repo, called, for example, `live`". The example pins `?ref=v0.0.3` in stage and `?ref=v0.0.1` in prod. [src] TG same file L60-141
- "you can version it (e.g., using Git tags ...), and promote a single, immutable version through each environment (e.g., qa → stage → prod)". Rollback: change the `ref`. [src] TG same file L173-175
- Local work: `--source` (or `TG_SOURCE`) points a unit at a local checkout of the modules repo. [src] TG same file L179-186. This is the Terragrunt form of the "dev on a local path" hybrid. [inference]
- Lock files: commit the `.terraform.lock.hcl` next to each `terragrunt.hcl`. [src] TG same file L190-194
- Mutability: a source is "pinned when its URL names a specific revision that a publisher does not reissue", for example "a Git semantic version tag". Terragrunt checks all other sources at each run, because a push can change them. The list includes "Git branches and `HEAD`". [src] TG `03-features/07-caching/04-cas/index.mdx` L74-75
- Promotion of a shared file inside one repo: run `qa`, then `stage`, then `prod` with `--working-dir`. [src] TG `03-features/01-units/02-includes.mdx` L532-545. The retired `_envcommon` had "no simple way to version the shared configuration". With stacks, "different environments can pin the version". [src] TG `08-migrate/04-terragrunt-stacks.mdx` L297
- Example repos: the live repo README calls the split "a recommended, Gruntwork best practice", so that teams "reference pinned versions of these patterns". [src] TGS `README.md` L98-100. Its stack files say "You'll typically want to pin this", but the live `source` has no `ref`. [src] TGS `prod/us-east-1/stateful-lambda-service/terragrunt.stack.hcl` L6-12. Inside the catalog repo, units call modules by a relative path, `../..//modules/mysql`. [src] TGC `units/mysql/terragrunt.hcl` L6. The old live example pins `?ref=v0.8.0` in qa, stage and prod. [src] TGL

## 5. Google Cloud (third-party copy, unverified)

- Root modules: put a `modules/` folder and an `environments/` folder (`dev`, `qa`, `prod`) under each service. Each environment folder has `backend.tf` and a `main.tf` that calls the service module. [unverified] GCP `root-modules.md`
- Version control: "Use environment branches for root configurations". "We recommend having a separate *branch* for each environment. Thus, changes to the Terraform configuration can be promoted by merging changes between the different branches." [unverified] GCP `version-control.md`
- Reusable modules: tag releases with SemVer. "use a version constraint to pin to the *major* version", for example `~> 20.0`. Publish reusable modules to a registry. [unverified] GCP `reusable-modules.md`, `general-style-structure.md`
- Check in `.terraform.lock.hcl` for root modules. [unverified] GCP `root-modules.md`
- The host `docs.cloud.google.com` has the primary pages for these facts.

## 6. Where the sources do not agree

- **One branch or one branch for each environment.** HashiCorp: `main` is the source of truth for all environments, and one canonical branch "works best". Google (unverified): one branch for each environment, and promotion by merge. Both are about the branch of the roots, not about a module `ref`. [src] [unverified]
- **How tight a pin.** HashiCorp style guide: major and minor. Google (unverified): major only. AWS: an exact version, or a full commit SHA. Gruntwork: an immutable version. [src] [docs] [unverified]
- **Where the modules live.** HashiCorp and Gruntwork prefer a separate repo. AWS and the HashiCorp monorepo section accept local paths for modules that only this repo uses. [src] [docs]
- **The Gruntwork stacks example** tells you to pin, but its own `source` has no `ref`. [src]

## 7. The four options

| Option | What the sources say | For | Against | Promotion `dev` → `preprod` → `prod` |
|---|---|---|---|---|
| 1. Local path `../../modules/x` | HashiCorp: the monorepo model, `./modules/<name>`, a directory for each environment that calls "the local modules". AWS: for "closely related modules". Google (unverified): `modules/` next to `environments/`. [src] [docs] | No tag and no release step. A PR that changes a module and a root plans both. One commit gives the full code of each environment. No download. | All environments read the same module code. An environment cannot stay on old code, other than by not applying it. Each module change plans in each root that calls it. | By commit: CI applies the same merged SHA to `dev`, then `preprod`, then `prod`, with a gate before each one. HashiCorp: run the workspaces "in order". Or by branch: Google (unverified) promotes by a merge between environment branches. [src] [inference] |
| 2. Git `?ref=` to a module tag in the same repo | Terraform supports `//subdir?ref=tag` and `depth=1`. HCP registry: a tag prefix and a source directory for a monorepo. Gruntwork: pin a tag in each environment, but in a separate repo. AWS: prefer a full commit SHA. No source describes a tag in the same repo as the roots. [src] [docs] | Each environment names its module version. Rollback is a `ref` change. It matches the owner's rule "one PR for each environment". | A module change must merge, and a tag must point to it, before a root can use it. A root PR fetches the whole repo from GitHub. A Git tag can move, and the lock file does not record the module. With `depth`, a SHA is not allowed. Two copies of the same code: the local folder and the tagged one. | By version: tag `cluster-v1.2.0`, then a PR for each environment that changes its `ref`. Hybrid: `dev` uses the local path, so the module PR plans in `dev`. Then the `preprod` and `prod` roots change to the tag. [src] [inference] |
| 3. Git `?ref=` to a release branch | Terraform accepts a branch. No source recommends it. Terragrunt: a branch is "probed on every run". AWS and Gruntwork ask for an immutable pin. [src] [docs] | Promotion is a merge into the branch, with no tag. | The code behind a ref changes with no change in the root. `init` keeps an old clone until `-upgrade`, so machines can differ. A plan cannot show the module change. | By merge into the branch, then `init -upgrade` and apply in each environment. There is no record of which commit each environment ran. [inference] |
| 4. Separate modules repo, or a registry | HashiCorp style guide: one repo for each module, publish to a registry. Gruntwork: a catalog repo apart from the live repo. Public registry: one repo for each module. HCP private registry: a monorepo works with a tag prefix and a source directory. [src] | Real versions, `version` constraints, deprecate and revoke (HCP). Access control for each repo. | A second repo, or HCP Terraform. A module change and its use are in two PRs in two places. HCP: "you depend on HCP Terraform ... for every `terraform init`". | By version: release the module, then a PR for each environment that changes `version` or `ref`. [src] [docs] |

## 8. Recommendation for `code/gpu-inference/` [inference]

The lab has one environment today. Later it adds `preprod` and `prod`, maybe in a second account. [issue]

1. **Now: option 1.** Each root in `env/<env>/<region>/<component>/` calls `../../../../modules/<component>`. This is the HashiCorp monorepo model and the AWS rule for modules that only this repo uses. With one environment, a pin gives nothing.
2. **Versions are inputs, not module code.** The issue already moves a Kubernetes, chart, image or AMI version one environment at a time, because each root names it. Option 1 does not change this. Only a change to the module code reaches all environments together.
3. **With a second environment: promote by commit.** CI applies the merged SHA to `dev` first. A GitHub environment gate holds `preprod` and `prod` until `dev` is healthy. This is "run in order" from HashiCorp. A failed `dev` apply stops the change before `prod`.
4. **Move to option 2 only for a real need.** The need: an environment must stay on old module code across more than one merge. Then use per-module tags such as `gpu-inference-cluster-v1.2.0`, and keep `dev` on the local path (the hybrid). Prefer a full commit SHA in the `ref`, with the tag in a comment, as AWS says. A tag can move, and the lock file does not record modules. If you pin a tag, protect the tag pattern with a GitHub ruleset. I did not read the GitHub docs for rulesets.
5. **Do not use option 3.** No source recommends it, and a branch can change under a root with no diff.
6. **Do not use option 4 now.** The public registry needs one repo for each module. The private registry needs HCP Terraform, and the lab uses a local CLI and S3 state.

## Not checked

- The Google pages on their primary host, because the proxy blocks `docs.cloud.google.com`. I also did not read the Google tutorial "Managing infrastructure as code", which the version control page links for promotion by branch.
- The HashiCorp pages on `developer.hashicorp.com` (blocked). I read the same files in WUD.
- The tutorial "module creation recommended pattern", which the style guide links.
- Whether Renovate can bump a Git `ref` of a module in a subfolder of the same repo, with a tag prefix.
- The GitHub docs for tag rulesets and immutable releases. TG `07-process/03-releases.mdx` says only that Terragrunt uses "GitHub's immutable releases" for its own tags.
- OpenTofu. Its module sources may differ.
- How the `gpu-inference` CI workflows find the changed roots, and whether they can apply environments in order.
- Atmos vendoring and Cloud Posse component versions.
