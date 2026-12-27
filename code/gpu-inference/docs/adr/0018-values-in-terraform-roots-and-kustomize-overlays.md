---
status: accepted
---

# Values in Terraform roots and Kustomize overlays

ADR 0015 put all values in `config/` and merged them with `config-builder` into one JSON file for each region. Terraform and Kustomize read that file. The lab now needs environments (`dev`, `preprod`, `perf`, `prod`) and more than one account. The standard workflow of Terraform is reusable modules and thin roots. The standard workflow of Kustomize is a base and overlays. So the values go into the files that use them, and no tool merges them. The design is in [`design.md`](../design.md#each-value-from-a-root-or-an-overlay-to-the-cluster) and the tracking issue is [#736](https://github.com/raghav19/engineersdaybook/issues/736).

## Decision

- **The folders.**

  | Folder | What it holds |
  |---|---|
  | `modules/<group>/<block>/` | one building block, for example `modules/storage/s3/` (one S3 bucket): the Terraform code, the defaults of all environments, `spec.yaml` and `tests/` |
  | `accounts/<account>/backend.s3.tfbackend` | the state bucket of the account. One file for each account |
  | `accounts/<account>/bootstrap/` | one root for each account. It calls `modules/storage/s3/` for the state bucket |
  | `accounts/<account>/envs/<env>/<region>/<component>/` | one root for each environment, region and component. Its module block gives the values as literals |
  | `kubernetes/addons/<name>/` and `kubernetes/apps/<name>/` | Kustomize: `base/`, then `envs/<env>/`, then `envs/<env>/<region>/` |

- **The order of the folders is account, then environment, then region.** A version goes to one environment at a time, so its PR changes one folder tree. Kustomize has the same order: `envs/<env>/<region>/`. `envs/` is the label folder in Terraform and in Kustomize. It keeps the environment folders apart from `bootstrap/` and the backend file. The path `accounts/dev/envs/dev/` shows which `dev` is the account. The region has no label folder, because a region name cannot be the same as another folder name.
- **`bootstrap` replaces `account`.** It is one root for each account, and it has no module of its own. It calls `modules/storage/s3/` as `module "state"` for the state bucket. Later it also calls the modules of the CI identity (the OIDC provider and the CI role). It also holds the budgets and the AMI bot role.
- **A module is a building block, not a component.** The components are `bootstrap`, `storage`, `network` and `cluster`. Each component is a set of roots with their own state. A module makes one part, for example one S3 bucket. A root can call more than one module. More than one root can call the same module. For example, the `bootstrap` root calls `modules/storage/s3/` for the state bucket, and the `storage` root calls it for the weights bucket. A module gets a new input with a change of its spec, when a root needs that input.
- **Each bucket of `modules/storage/s3/` has `prevent_destroy = true`.** Terraform does not accept a variable in a `lifecycle` block, so a root cannot set this value. Both buckets are kept data ([ADR 0003](0003-daily-destroy-with-a-persistent-s3-bucket-and-ecr.md)), so the same value is correct for each root.
- **The resource names in a module tell the object.** No placeholder names such as `this` or `main`.
  - The main object of the module has the noun of its kind: `aws_s3_bucket.bucket`, `aws_vpc.vpc`.
  - A resource that only sets one part of another resource has the name of that resource: `aws_s3_bucket_versioning.bucket`, `aws_s3_bucket_policy.bucket`.
  - When a module has more than one resource of a type, each name tells its role: `aws_subnet.private`, `aws_subnet.public`. The hook `tf-resource-name` has the list of roles.
- **A module default holds only a value that is the same in all environments and is not a version.** Examples: the subnet sizes and the bucket rules.
- **A version has no default.** Each root names its Kubernetes, chart, image and AMI versions. The Kustomize versions are in `envs/<env>/`. An upgrade is one PR for each environment: `dev`, then `preprod`, then `prod`.
- **A module finds the facts of the account and the region with data sources.** The region code comes from the AZ IDs ([ADR 0017](0017-names-from-the-project-and-the-region-code.md)). The account ID comes from `aws_caller_identity`. A root does not give them, and no account ID is in Git.
- **Environments and accounts.** The lab account is `dev`. It holds the `dev` environment. One account can hold more than one environment. A new environment selects its account in its own PR. Your credentials select the account: `AWS_PROFILE` on the host, the OIDC role of the account in CI.
- **The state.**
  - A root in `envs/` names only its key, `<env>/<region>/<component>.tfstate`. `-backend-config=../../../../backend.s3.tfbackend` gives the bucket, the region and `use_lockfile` of the account. The first root in `envs/` adds the backend file.
  - The `bootstrap` root has its full backend as literals: the bucket `gpu-inference-<account>-tfstate`, the key `bootstrap.tfstate`, the region and `use_lockfile`.
- **The bootstrap of a new account.** `just bootstrap` makes the empty bucket with the AWS CLI. Then the root adopts it with `import { to = module.state.aws_s3_bucket.bucket }`. Terraform accepts an `import` block only in a root, so the block is not in the module.
- **The bucket of the `dev` account is new.** Its name is `gpu-inference-dev-tfstate`, so its state starts empty. If the old bucket `gpu-inference-tfstate` exists, you delete it by hand from the host. No `moved` block is necessary.
- **The roots use local paths to `modules/`.** For example, the `storage` root: `source = "../../../../../../modules/storage/s3"`. A change to a module goes to each environment by commit. With a second environment, CI applies the same commit of `main` to `dev`, then `preprod`, then `prod`, with an approval before each one. No module tags, no `?ref=` and no release branches.
- **The contract is next to the module** ([#708](https://github.com/raghav19/engineersdaybook/issues/708)). `modules/<group>/<block>/spec.yaml` is the end state of the module. `variables.tf`, `prek.toml` and `tests/` complete the contract ([ADR 0019](0019-mock-plan-of-the-spec-in-the-review.md)).
- **The deleted parts of ADR 0015.** `config/`, `clusters/<region>/cluster.yaml`, each `setters.yaml`, `config-builder`, its pin and its build workflow, `value-injector`, `-var-file` and the `config` job of `up` and `down`.
- **Each module gets the hooks of its contract** ([ADR 0019](0019-mock-plan-of-the-spec-in-the-review.md)). `code/gpu-inference/prek.toml` runs `spec-validate.sh` and `code-validate.sh` in each module folder that has a changed file.

## Considered options

- **Keep `config/` and `config-builder` (ADR 0015).** It worked for one region. But each environment adds one more level to the merge. A PR diff does not show the value that a root gets. The repo also keeps its own merge tool. Terraform already stops on an unknown argument in a module block, so `setters.yaml` is not necessary for that check.
- **A folder for each region at the top (`live/<region>/`).** The values of `dev` and `preprod` in one region then share one folder. `envs/<env>/<region>/` keeps each environment apart.
- **Account, then region, then environment (`accounts/<account>/<region>/<env>/`).** This is the classic live repo of Gruntwork. But an upgrade of one environment then changes a folder tree in each region.
- **No account level (`env/<env>/` and `bootstrap/<account>/`).** Each environment then has its own backend file, and two environments in one account have two copies of the same bucket name. The path does not show the account of an environment.
- **A default for each version in the module.** One edit changes all environments at the same time. An upgrade must go to `dev` first.
- **Git sources with a tag for each module, in this repo.** Each module change needs a new tag and an edit of each root. The HashiCorp docs use local paths for modules in the same repo.
- **Git sources with `?ref=` to a release branch.** A branch moves, so the same root can get other code with no change in Git.
- **A separate repo for the modules, with tags.** A good model for many consumers. It is a later step, outside #736.
- **One module for each component (`modules/bootstrap/`).** The `storage` root then cannot use the code of the state bucket for the weights bucket. The same bucket rules are then in two modules.
- **The registry module `terraform-aws-modules/s3-bucket` 5.18.0.** Each resource is then in a nested module, and each resource address has a `[0]` index. Its code is not in this repo, so the spec-vs-code check cannot read it.
- **Terragrunt or Atmos.** One more tool to learn and to keep. Plain roots are sufficient for four environments.
- **Flux `postBuild` substitution.** The manifest holds a placeholder in place of a real value, and a misspelt name is silent.

## Consequences

- Some values are in two places, for example the cluster name in the Terraform root and in the overlay. They change almost never, so the lab accepts the copy. A change edits both files.
- A release edits the files in place. It adds no new file.
- A new environment is one folder in `accounts/<account>/envs/` and one `envs/<env>/` folder in each Kustomize component. A new account is one folder in `accounts/`, with its backend file and its `bootstrap/` root. A new region is one folder of roots and one overlay folder for each component.
- A mock test must override the data source of the AZ IDs, because the mock provider gives random values.
- prek and CI run the tests of each module and check its code against its `spec.yaml` ([#745](https://github.com/raghav19/engineersdaybook/pull/745)). They run no test in a root in `accounts/`.
