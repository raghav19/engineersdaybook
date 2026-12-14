# A reviewed Terraform plan as an OCI artifact: plan on the pull request, apply the same plan after the merge

Question: Can the GPU inference lab (`code/gpu-inference/`) run `terraform plan` on a pull request, keep the approved plan as an OCI artifact pinned by digest? Can it apply exactly that plan after the merge to `main`? What does a saved plan file hold, and what does `terraform apply <planfile>` check? Which tool packs the artifact? How do Atlantis, Digger, tfaction with tfcmt, and HCP Terraform tie the approved plan to the apply? Which credentials does each step need?
Source: `hashicorp/terraform` tag `v1.17.3` (commit `ae1d170d0a48`). The Terraform docs source `hashicorp/web-unified-docs` at `45641ae02939`, folder `content/terraform/v1.17.x` and `content/terraform-docs-common`. `suzuki-shunsuke/tfaction` at `5345e2ed73b3` (latest release v2.4.0, 2026-12-09) and `suzuki-shunsuke/tfaction-docs` at `d674ccf57c01`. `suzuki-shunsuke/tfcmt` at `43369d1bf565`. `runatlantis/atlantis` at `24a203cb94bc`, folder `runatlantis.io/docs`. `diggerhq/digger` at `46af362b7c55`, folder `docs`. `oras-project/oras` at `09f72e5d0006`. `google/go-containerregistry` at `859c4c5e3ab3`. `fluxcd/flux2` at `6aedc27d4ce7`. `fluxcd/pkg` at `2b519dc88e8b`. `opentofu/opentofu` at `7b2d2de40757`. `actions/starter-workflows` `deployments/terraform.yml` at `e3c451d60f11`. Two GitHub docs pages. All read on 2026-12-11. A local spike with Terraform v1.17.3 in the agent sandbox on 2026-12-11.
Related: [tfctl-cli-agent-harness](tfctl-cli-agent-harness.md): `tfctl` parses the `diagnostic` JSON lines of an HCP Terraform run log. `terraform plan -json` gives the same lines locally.
Related: [opentofu-and-hcl-contract-tools](opentofu-and-hcl-contract-tools.md): OpenTofu v1.13.11 (2026-11-30), MPL-2.0, CNCF sandbox. Not a drop-in for the `account` tests.
Known before this note: HashiCorp Terraform has no OCI module getter (no `oci://` in `hashicorp/terraform`). OpenTofu has `internal/getmodules/oci_getter.go`.

Evidence tags: [src] a repo file that I read. [doc] a docs page that I read, from its source repo or the web. [measured] a command that I ran. [repo] a file in this repo. [inference] my conclusion from the facts above it.

Blocked hosts: `developer.hashicorp.com` ("proxy refused the connection"). I read the docs source in `hashicorp/web-unified-docs` in its place. That repo does not have the tutorial "Running Terraform in automation", so I did not read it. `suzuki-shunsuke.github.io` ("proxy refused the connection"). I read the docs source in `suzuki-shunsuke/tfaction-docs` and `tfaction/skills/` in its place.

## Answer

1. A saved plan is a zip file. It holds the plan, the prior state, the full configuration, the dependency lock file and the backend config. Sensitive values are in plain text. [src] [doc] [measured]
2. `terraform apply <planfile>` refuses four types of plan. They are a plan from another Terraform version, a plan with other dependency locks, a plan for another workspace or lineage, and a stale plan. It does not check the Git commit. [src] [measured]
3. `flux push artifact` packs a folder as one OCI artifact, records the Git source and revision, and prints the digest. `oras` can do the same with custom media types. `crane` makes images, not artifacts. None of the three needs a Docker daemon. [src] [inference]
4. Each established tool ties the apply to the plan in a different way. tfaction looks up the plan run by the PR head SHA and checks a SHA-256. Atlantis applies before the merge, with locks and a plan hash. HCP Terraform makes a new plan after the merge. When the state changed, Terraform itself refuses the old plan. Each tool then makes a new plan. [src] [doc]
5. Recommendation [inference]: keep the plan in the private GHCR namespace, pin the digest in the pull request, and apply from the host by digest. When Terraform says "Saved plan is stale", make a new plan and review it again. Details are in section 5. The owner chose `crane` as the tool and apply after the merge as the default (section 6).

## 1. The saved plan file and the rules of `terraform apply <planfile>`

### What the file holds

| Fact | Evidence |
|---|---|
| "A plan file contains the planned changes along with the configuration and state snapshot that they are based on." | [src] `internal/plans/planfile/doc.go` |
| The zip has `tfplan`, `tfstate`, `tfstate-prev`, a `tfconfig/` folder and `.terraform.lock.hcl`. | [src] `internal/plans/planfile/writer.go:64-135`, `reader.go:20-22` |
| `tfplan` holds the input variable values (`Variables`), the backend type, its config and the workspace (`Backend`). | [src] `internal/plans/planfile/tfplan.go:178-230`, `internal/plans/plan.go:227-243` |
| The docs say that the file contains "your full configuration, all of the values associated with planned changes, and all of the plan options including the input variables". Sensitive data "will be saved in cleartext in the plan file". "Treat any saved plan files as potentially-sensitive artifacts." | [doc] `content/terraform/v1.17.x/docs/cli/commands/plan.mdx:348-353` |
| A `sensitive` value is in state and plan files. An `ephemeral` variable is not in state and plan files. | [doc] `content/terraform/v1.17.x/docs/language/manage-sensitive-data/index.mdx:38,121,146` |
| Spike: a variable with `sensitive = true` and the value `s3cr3t-canary`. The entries were `tfplan`, `tfstate`, `tfstate-prev`, `tfconfig/m-/main.tf`, `tfconfig/modules.json` and `.terraform.lock.hcl`. The canary was in `tfplan` as plain bytes. `terraform show -json` printed the canary. | [measured] Terraform v1.17.3 |

### What `terraform apply <planfile>` checks

| Check | Message | Evidence |
|---|---|---|
| The Terraform version must be the same. | "plan file was created by Terraform %s, but this is %s; plan files cannot be transferred between different Terraform versions" | [src] `internal/plans/planfile/tfplan.go:61-62` |
| The lock file of the working directory must match the configuration in the plan, and it must be equal to the lock file in the plan. | "Inconsistent dependency lock file" ... "A saved plan can be applied only to the same configuration it was created from." | [src] `internal/backend/local/backend_local.go:282-299,404-422` |
| The state lineage must be the same. | "Saved plan does not match the given state" | [src] `internal/backend/local/backend_local.go:325-331` |
| The state serial must be the same. A plan made from an empty state compares only the serial. | "Saved plan is stale" ... "the state was changed by another operation after the plan was created." | [src] `internal/backend/local/backend_local.go:312-340` |
| The current workspace must be the workspace in the plan. | `errWrongWorkspaceForPlan` | [src] `internal/command/meta_backend.go:332-358` |
| The backend comes from the plan, not from the configuration. | `BackendForLocalPlan` decodes `plan.Backend.Config` | [src] `internal/command/apply.go:237-257`, `internal/command/meta_backend.go` (case `plan.Backend != nil`) |
| A `-var` or `-var-file` value that differs from the plan is an error. An environment variable that differs gives a warning. Terraform accepts an equal value. | "Can't change variable when applying a saved plan" | [src] `internal/backend/local/backend_apply.go:355-400`. [measured]: a different `-var-file` failed, the same `-var-file` passed. |
| With a saved plan, apply takes no planning options, and it does not ask for approval. "Terraform interprets the act of passing the plan file as the approval." | | [doc] `content/terraform/v1.17.x/docs/cli/commands/apply.mdx:33-55` |

- Spike, stale plan: I made plan `p1` and plan `p2` from the same state. Then I applied `p1`. Then `apply p2` failed with "Saved plan is stale". [measured]
- Spike, other folder: I copied a plan and the state to a new folder with a different `main.tf`. The apply changed the resource as the plan said. So the apply uses the configuration in the plan, not the files in the folder. That config had no provider, so the lock check did not apply. [measured]
- So the apply step needs the same Terraform version, `terraform init` with the same `.terraform.lock.hcl`, the same workspace and an unchanged state serial. It does not need the same Git checkout. [inference]
- `terraform plan` takes the state lock by default (`-lock` is `true`). With `use_lockfile = true` the plan therefore writes a lock object in the state bucket. [src] `internal/command/arguments/extended.go:270`. [doc] `plan.mdx:322-324`. See also [aws-vpc-eks-lab-facts](aws-vpc-eks-lab-facts.md) for `use_lockfile`.
- Not checked: the tutorial "Running Terraform in automation" (blocked host). I did not read its advice for a plan and an apply on different machines.

### A stale plan after the merge

- Terraform refuses the plan only when the state changed. It does not see that `main` moved. If another PR merged but nobody applied it, the old plan still applies. [src] [inference]
- The plan holds its own configuration. So a newer `main` cannot change what the plan does. Two PRs can change the same component. The plan of the second PR then does not include the change of the first PR. The apply of the first PR changes the state serial, so Terraform refuses the second plan. [inference]
- Recovery: make a new plan from the new `main`, review it, and apply it. tfaction calls this a "follow-up PR". [src] `tfaction/skills/tfaction/references/follow-up-pr.md`

## 2. Pack, push and pull by digest

The artifact holds `tfplan`, `.terraform.lock.hcl`, `config.json` and a human-readable `plan.txt`. The component code is already in the plan (`tfconfig/`). [src] [inference]

| | `flux push artifact` | `oras push` | `crane append` |
|---|---|---|---|
| What it makes | A tar+gzip of a folder or one file | An OCI artifact with one layer for each file | A container image with a new layer from a tarball |
| Media types | Config `application/vnd.cncf.flux.config.v1+json`, layer `application/vnd.cncf.flux.content.v1.tar+gzip` [src] `fluxcd/pkg` `oci/globals.go:26-33` | Default layer `application/vnd.oci.image.layer.v1.tar`, a media type for each file, `--artifact-type` [src] `oras` `cmd/oras/root/push.go:86-156` | Image media types. `--oci-empty-base` gives OCI types in place of Docker types. No artifact type option. [src] `cmd/crane/doc/crane_append.md` |
| Git link | `--source` and `--revision '<branch>@sha1:<sha>'` [src] `flux2` `cmd/flux/push_artifact.go:48-53,132-133` | `--annotation` [src] `push.go:123` | `crane mutate` (not checked) |
| Digest output | `-o json` gives `repository` and `digest` [src] `push_artifact.go:139-140,289-334` | `--format go-template="{{.digest}}"` [src] `push.go:111-114` | `crane digest` (doc list) |
| Pull by digest | `flux pull artifact oci://<repo>@sha256:<digest> --output <dir>`. The URL parser uses `name.ParseReference`. [src] `fluxcd/pkg` `oci/url.go:27-38`, `flux2` `cmd/flux/pull_artifact.go:38-39` | `oras pull <ref>`. The examples show tags only. [src] `cmd/oras/root/pull.go:69-101` | `crane export <image> <tar>` [src] `crane_export.md` |
| Same digest twice | `--reproducible` sets the created time to 1970 [src] `push_artifact.go:142` | `SOURCE_DATE_EPOCH` [src] `push.go:144` | |
| Docker daemon | No | No | No |
| In the sandbox | `flux` 2.10 [measured] | Not installed [measured] | `crane` 0.22 [measured] |
| In this repo | Part 3 pushes rendered manifests with it. [repo] [rendered-manifest-pattern](rendered-manifest-pattern.md) | No | `.devcontainer/lifecycle/on-create.sh:34` |

- `flux` records the commit, and the repo uses it already. The flux media types are a convention for Flux, not for Terraform. No Flux controller will pull this artifact. [inference]
- `crane` is in the sandbox and needs no Docker daemon. The plan folder goes in one image layer. `crane append` takes `-f, --new_layer` (a tarball), `-t, --new_tag` and `--oci-empty-base`. `crane export IMAGE|- TARBALL|-` writes the filesystem of the image as a tarball, and `-` is stdout. [src] `cmd/crane/doc/crane_append.md`, `crane_export.md`
- The owner chose `crane` on 2026-12-11, because it is the more generic tool (section 6).
- `oras` is the best fit for a strict artifact type such as `application/vnd.gpu-inference.tfplan.v1`. It is a new tool for the lab. [inference]

### OpenTofu

- OpenTofu can encrypt state and plan files with AWS KMS or PBKDF2. [doc] `opentofu` `website/docs/language/state/encryption.mdx:45-47,177`
- The docs say that encryption "does not protect against replay attack (an attacker using an older state or plan file and tricking you into running it)". Encryption also cannot protect sensitive values from the person who runs `tofu`. [doc] `encryption.mdx:57`
- OpenTofu reads modules and provider mirrors from OCI registries. It does not store plans in a registry. [doc] `website/docs/cli/oci_registries/index.mdx`
- So OpenTofu adds plan encryption only. It does not change the flow. A switch from Terraform 1.17.3 for this one feature is not necessary for Phase 1. [inference]

## 3. Established patterns

| Tool | Where the plan is | How the apply finds the approved plan | When `main` moved |
|---|---|---|---|
| tfaction | GitHub Actions artifacts for each PR and working directory (since v0.7.0). With `plan_file_s3`: S3, plus a metadata file with a SHA-256 in GitHub artifacts. [doc] `tfaction-docs/docs/feature/plan-file.md`, `tfaction/skills/tfaction/references/plan-file-s3.md` | After the merge, `apply` finds the plan run by the PR branch and the PR head SHA. It stops if the run head SHA differs from the PR head SHA. With S3 it checks the SHA-256 and stops on a mismatch. [src] `src/actions/apply/terraform.ts:278-383`. [doc] `plan-file-s3.md:62-64` | CI updates a PR branch that is behind the base branch. After an apply, `update-pr-branch` updates the other PRs of the same root module. A failed apply needs a new PR ("follow-up PR"). [doc] `references/update-pr-branch.md:9-15`, `references/follow-up-pr.md:7-10` |
| tfcmt | It stores no plan. It posts the plan and apply results as PR comments. tfaction uses it. [src] `tfcmt/README.md`, `tfaction-docs/docs/feature/tfcmt.md` | n/a | n/a |
| Atlantis | On the disk of the server, under `--data-dir`. [doc] `runatlantis.io/docs/faq.md:17`, `deployment.md:31` | Apply happens on the PR before the merge. `plan` locks the directory and workspace until the PR merges or closes. Before `apply` it compares the plan file with the hash that it recorded at plan time. It deletes a file that does not match. [doc] `locking.md:3,18-29`, `custom-workflows.md:740-746` | `undiverged` (with `--checkout-strategy=merge`) stops an apply if the base branch changed after the latest plan. An approval is not tied to a plan. Atlantis checks it at apply time. [doc] `command-requirements.md:106-114,230-233`, `checkout-strategy.md:60-64` |
| Digger | GitHub artifacts (deprecated), S3, GCS or Azure, with `upload-plan-destination`. [doc] `docs/ce/howto/plan-artifacts.mdx` | Default: apply on the PR, with locks for each PR. `apply_after_merge` or `on_commit_to_default: [digger apply]` applies after the merge. [doc] `howto/apply-on-merge.mdx`, `reference/digger.yml.mdx:190-192` | `undiverged` stops an apply when the base branch changed since the PR was opened. [doc] `howto/apply-requirements.mdx:61-66`. Not checked: whether an apply after the merge uses the PR plan artifact. |
| HCP Terraform (VCS workflow) | In HCP Terraform. | A PR gets a speculative plan, which cannot be applied. A merge queues a new run, which plans again and waits for "Confirm & Apply" unless auto-apply is on. HCP Terraform locks a run to one configuration version and one set of variable values. [doc] `cloud-docs/workspaces/run/ui.mdx:21-23,69-83`, `run/remote-operations.mdx:51-60` | Runs go in a queue for each workspace. Each run plans from the current state, so a stale plan cannot occur. [doc] `remote-operations.mdx:51-53` |
| GitHub starter workflow | No saved plan. | `pull_request` runs `terraform plan`. A push to the default branch runs `terraform apply -auto-approve`, which makes a new plan. It suggests a "strict" status check. [src] `actions/starter-workflows` `deployments/terraform.yml` | The new plan at apply time can differ from the reviewed plan. [inference] |

- Only tfaction applies the PR plan after the merge. It ties the plan to the PR head SHA, and Terraform's own checks catch a stale state. [src] [inference]
- Atlantis and Digger avoid the stale case by default: they apply before the merge and hold a lock until the merge. [doc]
- tfaction warns: anyone with read access to Actions can download a GitHub artifact, so a secret in a plan file leaks to them. It suggests separate plan and apply roles, `s3:PutObject` only for the plan role, and `s3:GetObject` only for the apply role. [doc] `plan-file-s3.md:12-14,70-80`

## 4. Security and credentials

### Who can read the plan

- GitHub Actions artifacts: "Read access to the repository is required" to download them. This repo is public, so read access is open to all. Do not keep a plan in GitHub artifacts here. [doc] https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts (2026-12-11). [inference]
- GHCR: a package can be private. A package linked to a repository takes its permissions from the repository by default. You can turn off this inheritance and set granular permissions. Write access can upload and download. Read access can download. [doc] https://docs.github.com/en/packages/learn-github-packages/about-permissions-for-github-packages (2026-12-11)
- The tool images of the lab are already private in GHCR. [repo] `.github/workflows/gpu-inference-tools.yaml`
- A GHCR write token can also read. So the split of tfaction (the plan job can write but not read) is not possible with one GHCR token. [doc] [inference]
- The plan holds the prior state. That state has ARNs, so it has the AWS account ID. The repo is public. So do not post `terraform show` output as a PR comment (the tfcmt pattern). Keep it in the private artifact, or in a step summary of a private log. [inference]

### Encryption options

| Option | Effect | Evidence |
|---|---|---|
| No secrets in the plan: `ephemeral` variables and write-only arguments | The value is not in the state or the plan. | [doc] `manage-sensitive-data/index.mdx:38,146` |
| A private GHCR package | Access control only. No encryption that the owner controls. | [doc] GitHub packages page |
| Encrypt `tfplan` before the push (for example with KMS envelope encryption) | Adds a key and a tool. The digest pins the encrypted bytes. | [inference] |
| OpenTofu plan encryption | Native, but needs a switch to OpenTofu. | [doc] `encryption.mdx` |

- The components `account`, `storage` and `network` make a bucket and a VPC. I expect no secret values in their plans, only IDs and ARNs. A private package is enough for Phase 1. [inference]

### Credentials for each step

| Step | Needs | Today (Phase 1) | Later (CI role) |
|---|---|---|---|
| Plan | AWS read for refresh, read of the state object, write and delete of the `.tflock` object | Host: the IAM user with assume role. Sandbox: `aws_auth` of iron-proxy signs with the role credentials. [repo] `.devcontainer/policy/agent.yaml:155-158,222-226`, [iron-proxy-aws-auth](iron-proxy-aws-auth.md) | A plan role with trust `sub = repo:<org>/<repo>:pull_request`. [doc] [github-oidc-aws-trust-claims](github-oidc-aws-trust-claims.md) |
| Push the artifact | GHCR write | Host: a GHCR token. Sandbox: the proxy swaps the placeholder token, and it allows writes only under `/v2/raghav19/*`. [repo] `agent.yaml:140-145,208-210` | `GITHUB_TOKEN` with package write, or the Bitwarden token as in the tools workflow. [repo] [doc] |
| Pull and apply | GHCR read, AWS write for the resources and the state | Host only. The owner applies. [inference] from the task context | An apply role with trust `sub = repo:<org>/<repo>:environment:<name>` and `ref = refs/heads/main`. An environment reviewer is the approval. [doc] [github-oidc-aws-trust-claims](github-oidc-aws-trust-claims.md) |

## 5. Recommendation for the lab [inference]

The smallest flow that keeps "apply only the approved plan, pinned by digest", with no CI role:

1. Plan on the PR branch, on the host or in the sandbox, for one region and one component: `just tf-plan -out=tfplan`. Write `plan.txt` with `terraform show -no-color tfplan`. Do not use `show -json` (it prints sensitive values).
2. Copy `tfplan`, `plan.txt`, `.terraform.lock.hcl` and `build/<region>/config.json` to one folder. Pack it with `tar -C <folder> -cf plan.tar .`. Push it with `crane append --oci-empty-base -f plan.tar -t ghcr.io/raghav19/gpu-inference/plans/<region>-<component>:<sha12>`, then read the digest with `crane digest`. Keep the package private.
3. Write the digest in the PR description, or commit it as a pin file. A pin file changes no Terraform file, so the plan stays valid. The owner reviews `plan.txt` from the artifact and approves the PR.
4. After the merge, on the host: `crane export ghcr.io/raghav19/gpu-inference/plans/<region>-<component>@sha256:<digest> - | tar -x -C <dir>`. Run `just tf-init` in the component. Run `terraform apply <dir>/tfplan` with no `-var-file`. A new recipe `tf-apply-plan <digest>` can hold these steps.
5. Terraform itself refuses another version, other provider locks, another workspace and a changed state. On "Saved plan is stale", go back to step 1 from `main` and review again.
6. Merge and apply one PR at a time for each component. This keeps the order of the applies the same as the order of the merges.
7. Later, with the CI role: step 1 and step 2 run in a `pull_request` job with the plan role. Step 4 runs in a `push` job on `main` with an environment and the apply role. The digest stays the link between the two jobs.

- What this flow does not give: a proof that the artifact came from the reviewed commit. A cosign signature or the `--revision` annotation, which the apply checks against the PR head SHA, would add it. tfaction does the SHA check. [inference]
- A simpler option: apply before the merge, as Atlantis and Digger do by default. The owner applies from the host on the PR branch and then merges. This needs no artifact. But `main` then trails the infrastructure, and the "pinned by digest" goal is lost. [doc] [inference]

## 6. Decisions of the owner on 2026-12-11

| Topic | Decision |
|---|---|
| Default flow | Plan on the PR, review, merge, then apply the reviewed plan by digest. Not apply before the merge. |
| Where the plan runs | On the host or in the sandbox, with `just tf-plan`. No plan job in CI for now: CI has no AWS role, and the OIDC setup is a separate piece of work. |
| Tool for the package | `crane`, not `flux`. |
| PR comment | The resource addresses and their actions only, for example `+ aws_s3_bucket.state`, and the summary line. No values, because the plan holds ARNs with the account ID, and the repo is public. |
| Order | Merge and apply one PR at a time. |

## 7. Apply before the merge, and more environments [inference]

- Atlantis and Digger apply before the merge to the real environment, the same one that `main` describes. Atlantis runs on a server that you host, with its own cloud credentials. It keeps the plan files under `--data-dir`. Digger runs Terraform in the GitHub Actions jobs of the repo. [doc] section 3
- With one environment, an apply before the merge changes the real environment before the merge. If the apply breaks it, the break is already there. A lock until the merge stops a second PR, but it does not undo the break.
- At scale, teams use one environment for each stage (for example `dev`, `staging`, `prod`), often one AWS account each, with one state each. The same code goes through the stages, and only the values change. A plan holds the state of one environment, so each environment needs its own plan and its own approval. Terraform has no rollback: a broken apply needs a new change (revert or fix), then a new plan and apply.
- The lab has one environment (one account, us-east-1). A second environment would double the cost of the NAT gateways and, from Phase 2, of EKS. The `config/` levels could take an environment level (`config/envs/<env>/`) and the state key `<env>/<region>/<component>.tfstate` later.

## Not checked

- The advice in the HashiCorp tutorial "Running Terraform in automation" (blocked host).
- A live push and pull of a plan to GHCR, and a plan with the AWS provider and the S3 backend.
- Whether `terraform init -backend=false` is enough before `apply <planfile>`, because the backend comes from the plan.
- Whether Digger applies the PR plan artifact after the merge.
- Whether a GHCR package with a link to a public repository can stay private. The tools workflow suggests yes. I did not read a rule for this.
