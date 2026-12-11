# A bot that updates the EKS AMI pin of a Karpenter EC2NodeClass

Question: How can a bot keep the pin `alias: al2023@vYYYYMMDD` of a Karpenter `EC2NodeClass` up to date? It must open a pull request for each new EKS AMI release, with no human edit. The options are Renovate (a custom regex manager or the `aws-machine-image` datasource) and a scheduled GitHub Actions workflow that reads an SSM public parameter. The question comes from the GPU inference lab (`code/gpu-inference/`) and the TODO in its ADR 0014.

Related: [github-oidc-aws-trust-claims](github-oidc-aws-trust-claims.md): the claims that the trust policy of an OIDC role can check, for example `ref` and `environment`.

Related: [karpenter-eks-design-rules](karpenter-eks-design-rules.md): the alias form `family@version` and the `@latest` warning. This note adds how the alias version becomes an SSM path, and how a bot changes it.

Related: [karpenter-kwok-k3s](karpenter-kwok-k3s.md): the measured drift roll and the budget window event. This note adds the budget fields from the source and the AMI drift check.

Related: [eks-gpu-ami-family](eks-gpu-ami-family.md): the AMI family choice and the toolkit 1.20.2 issue behind the v20261112 pin. This note adds how a bot moves that pin.
Related: [github-actions-bot-commits-on-pull-requests](github-actions-bot-commits-on-pull-requests.md): corrects the `GITHUB_TOKEN` quote of section 3 for `pull_request` events. GitHub now creates the run, and the run waits for approval. A GitHub App token or a PAT still starts the run with no prompt.

Research date: 2026-12-10.

Evidence tags: [doc] a docs page that I opened. [src] a source file, a release page or a tag list on GitHub that I opened. [repo] a file or a commit in this repo. [search] a search result summary. I did not open the page. [inference] my conclusion from the facts above it. [unverified] I opened no primary source for it.

Versions read:

- `renovatebot/renovate` at `main`, commits `68fffd0` and `d6a1d5b` (read on 2026-12-10). The latest release is 45.28.0, of 2026-12-10.
- `aws/karpenter-provider-aws` tag `v1.15.4`. `kubernetes-sigs/karpenter` tag `v1.15.2`.
- `awslabs/amazon-eks-ami` releases and tags, up to `v20261204`.
- `aws-actions/configure-aws-credentials` at commit `8d5ef86`. `peter-evans/create-pull-request` at commit `b7e12f4` (latest release v8.1.3).

Blocked hosts: the sandbox proxy refused `docs.renovatebot.com`, `docs.github.com` and `karpenter.sh`. Thus the Renovate facts come from the Renovate source. The Karpenter facts come from the Karpenter source. The `GITHUB_TOKEN` fact comes from a quote of the GitHub docs in the `peter-evans/create-pull-request` docs, and from this repo. I did not read the docs files of these projects on GitHub.

In this note, "R" means `https://github.com/renovatebot/renovate/blob/main/`. "KA" means `https://github.com/aws/karpenter-provider-aws/blob/v1.15.4/`. "KS" means `https://github.com/kubernetes-sigs/karpenter/blob/v1.15.2/`.

## Short answer

| Question | Answer | Evidence |
|---|---|---|
| 1. Renovate regex manager on `awslabs/amazon-eks-ami` | Yes, it can work. Each tag has the form `vYYYYMMDD`. The tag is the same string as the alias version. Use `versioning: loose`. I did not run it. | [src] [inference] |
| 2. Renovate `aws-machine-image` | It returns AMI IDs. It needs AWS credentials for `DescribeImages`. It does not fit an alias pin. | [src] [inference] |
| 3. Scheduled workflow with SSM | Read `/aws/service/eks/optimized-ami/<k8s>/amazon-linux-2023/x86_64/nvidia/recommended/release_version`. It needs AWS credentials (an OIDC role). Open the PR with a PAT or a GitHub App token, not the `GITHUB_TOKEN`. | [doc] [src] [repo] |
| 4. Rollout after merge | Karpenter resolves the new alias to new AMI IDs and marks the old nodes `Drifted` (reason `AMIDrift`). Budgets with `reasons: [Drifted]`, `nodes`, `schedule` and `duration` control the replacement. | [src] |
| 5. Gate | Renovate `minimumReleaseAge` counts from the GitHub release time. Renovate automerge waits for the checks. In this repo, auto-merge is not safe: no check can boot a GPU node. | [src] [inference] |
| 6. Recommendation | Today the lab uses `@latest`, so it needs no bot. For a pin, use Renovate with a regex manager and the `github-releases` datasource, with no automerge. | [inference] |

## 1. Renovate with a custom regex manager

### The tags and the releases of `awslabs/amazon-eks-ami`

- The 15 latest tags are `v20260903` to `v20261204`. Each has the form `v` and 8 digits [src] ([tags](https://github.com/awslabs/amazon-eks-ami/tags)). I did not read the older tags.
- Each release has the name `AMI Release vYYYYMMDD`. No release in the latest 8 is a draft or a prerelease [src] ([releases](https://github.com/awslabs/amazon-eks-ami/releases)).
- The date in the tag is not the date of the release. GitHub shows the publication of `v20261204` at 2026-12-09T04:39Z, and of `v20261112` on 2026-11-14 [src].
- Two tags can point to the same commit. `v20261112` and `v20261119` both point to `34efd7b` [src]. Thus the tag is a release name, not a code version [inference].
- The release `v20261204` covers Kubernetes 1.32 to 1.37. For each version it lists the AMI `amazon-eks-node-al2023-x86_64-nvidia-<k8s>-v20261204`. The "Release version" column has the form `1.37.3-20261204` [src] ([v20261204](https://github.com/awslabs/amazon-eks-ami/releases/tag/v20261204)).
- One release covers all AMI types: AL2023 x86_64 and arm64, standard, NVIDIA and Neuron [src]. Thus one tag per release is sufficient for the pin [inference].

### How Karpenter uses the alias version

- For AL2023, Karpenter builds this SSM path for each variant: `/aws/service/eks/optimized-ami/<k8s>/amazon-linux-2023/<arch>/<variant>/amazon-eks-node-al2023-<arch>-<variant>-<k8s>-<version>/image_id`. With `@latest`, the last segment is `recommended` [src] (KA`pkg/providers/amifamily/al2023.go`).
- The variants are `standard`, `nvidia` and `neuron` for x86_64, and `standard` and `nvidia` for arm64 [src] (same file).
- Karpenter skips a variant when its parameter is missing. It fails the alias only when no variant resolves [src] (same file). Thus a release with no NVIDIA parameter in the Region can give no AMI for a GPU type, with no error on the alias [inference]. Test this before you depend on it.
- The `<version>` part is the tag string, for example `v20261204` [src] [inference]. Thus a bot can copy the tag into the alias with no change [inference].

### Which versioning handles `v20261204`

- Renovate `loose` versioning accepts an optional `v` or `V`, then up to 6 numbers with dots, then a suffix. It compares each number as a big integer [src] (R`lib/modules/versioning/loose/index.ts`). Thus `v20261204` parses as the single number 20261204, and a later date is a larger number [inference].
- `loose` rejects a string of 7 to 40 hex characters that is not all digits, as a commit hash [src] (same file). `v20261204` starts with `v`, so this rule does not apply [inference].
- Each new tag changes the first number. Thus Renovate sees each update as a major update [inference].
- A `regex` versioning such as `regex:^v(?<major>\d{4})(?<minor>\d{2})(?<patch>\d{2})$` can also work [unverified]. I did not read its source.

### Datasource: `github-releases` or `github-tags`

- `github-releases` takes the release time from the GraphQL field `publishedAt` [src] (R`lib/util/github/graphql/query-adapters/releases-query-adapter.ts`). Thus `minimumReleaseAge` counts from the publication of the release, not from the date in the tag [inference].
- I did not read which time `github-tags` uses [unverified]. A tag can exist days before its release (see `v20261204` above). Thus `github-releases` is the safer choice [inference].

### Config sketch (not run)

The regex manager fields `depNameTemplate`, `datasourceTemplate` and `versioningTemplate` exist [src] (R`lib/modules/manager/custom/regex/types.ts`). The option `managerFilePatterns` exists [src] (R`lib/config/options/index.ts`). I did not run this config, and I did not run `renovate-config-validator` on it.

```json
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "customManagers": [
    {
      "customType": "regex",
      "managerFilePatterns": ["/^code/gpu-inference/.+\\.ya?ml$/"],
      "matchStrings": ["alias:\\s*al2023@(?<currentValue>v\\d{8})"],
      "depNameTemplate": "awslabs/amazon-eks-ami",
      "datasourceTemplate": "github-releases",
      "versioningTemplate": "loose"
    }
  ],
  "packageRules": [
    {
      "matchDepNames": ["awslabs/amazon-eks-ami"],
      "minimumReleaseAge": "3 days",
      "automerge": false
    }
  ]
}
```

The `github-releases` datasource needs a GitHub token for the API [inference]. The Renovate run that opens the PR needs a token that is not the `GITHUB_TOKEN` (see section 3).

## 2. Renovate `aws-machine-image` datasource

Source: R`lib/modules/datasource/aws-machine-image/index.ts` [src].

- The package name is a JSON array. It holds EC2 `DescribeImages` filters (objects with `Name` and `Values`). It can also hold client settings (`region`, `profile`).
- Renovate calls `DescribeImages` and sorts the images by `CreationDate`.
- Each release has the AMI ID as the version, the AMI name as the digest, and `CreationDate` as the release time. Renovate marks an image with a past `DeprecationTime` as deprecated.
- The default versioning is `aws-machine-image`.
- Credentials: a host rule with `hostType: aws-machine-image` gives the access key ID (`username`), the secret key (`password`) and an optional session token (`token`). With no host rule, Renovate uses the AWS SDK default provider chain, with the optional `profile`.
- Thus the IAM principal needs `ec2:DescribeImages` [inference].

Fit for this repo [inference]:

- The datasource writes an AMI ID such as `ami-0123...`. That fits `amiSelectorTerms: [{id: ami-...}]`, not `alias: al2023@v...`.
- An AMI ID is different in each Region and for each variant. The pool needs one ID for the NVIDIA variant and one for each other variant. With IDs, the `EC2NodeClass` must also state the AMI family, which the alias gives now.
- Thus this datasource does not fit an alias pin. It also adds AWS credentials to Renovate.

## 3. A scheduled GitHub Actions workflow with the SSM public parameter

### The parameter

- The EKS guide gives `/aws/service/eks/optimized-ami/<kubernetes-version>/<ami-type>/recommended/image_id`. For AL2023 NVIDIA x86_64, `<ami-type>` is `amazon-linux-2023/x86_64/nvidia` [doc] ([retrieve-ami-id](https://docs.aws.amazon.com/eks/latest/userguide/retrieve-ami-id.html)).
- A `release_version` leaf is next to `image_id`. The `terraform-aws-modules/eks` managed node group module reads `/aws/service/eks/optimized-ami/<k8s>/amazon-linux-2023/x86_64/nvidia/recommended/release_version` [src] ([main.tf](https://github.com/terraform-aws-modules/terraform-aws-eks/blob/master/modules/eks-managed-node-group/main.tf)).
- The SSM guide shows the JSON value of an older `recommended` parameter: `image_id`, `image_name` and `release_version` (`1.14.9-20201007`) [doc] ([EKS public parameter](https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-public-parameters-eks.html)).
- Thus for Kubernetes 1.37 the value is `1.37.3-20261204`, and the alias version is `v` plus the part after the `-` [inference]. I did not read the live value, because the sandbox has no AWS credentials.
- To check one release in the Region, read the versioned path from section 1: `.../x86_64/nvidia/amazon-eks-node-al2023-x86_64-nvidia-1.37-v20261204/image_id` [src] [inference].
- "Not all public parameters are published to every AWS Region" [doc] ([finding public parameters](https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-finding-public-parameters.html)).

### Credentials

- "The IAM principal that you use must have the `ssm:GetParameter` IAM permission to retrieve the Amazon EKS optimized AMI metadata" [doc] (retrieve-ami-id). Thus a public parameter still needs AWS credentials.
- In GitHub Actions, `aws-actions/configure-aws-credentials` uses GitHub OIDC when the job has `permissions: id-token: write`. You give it `role-to-assume` and `aws-region` [src] ([README](https://github.com/aws-actions/configure-aws-credentials#readme)).
- This repo has no AWS role for GitHub Actions today. `git grep` finds no `configure-aws-credentials` and no `id-token` in `.github/` or `code/gpu-inference/` [repo].
- The SSM API cost for public parameters: I did not read the price page [unverified].

### How the workflow opens the PR

- "When you use the repository's `GITHUB_TOKEN` to perform tasks, events triggered by the `GITHUB_TOKEN` will not create a new workflow run." This is the GitHub docs text, quoted in the `create-pull-request` docs [src] ([concepts-guidelines](https://github.com/peter-evans/create-pull-request/blob/main/docs/concepts-guidelines.md)). The same page says: "If you have `on: pull_request` or `on: push` workflows acting as checks on pull requests, they will not run."
- This repo already found the same fact. The removed `renovate.yaml` says: "a PR from the GITHUB_TOKEN does not start CI" [repo] (commit `bf21951`). `code/github-actions-token-scope/docs/token-scope.md` says it too [repo].
- This repo already has the pattern. `publish-sandbox-image.yaml` reads `PIN_PR_TOKEN` from Bitwarden, writes the pin on the branch `pin-sandbox-image`, and opens one PR or updates the open PR with `gh` [repo].
- `peter-evans/create-pull-request` (v8.1.3) is a known action for the same job [src].
- I could not read the exceptions of the GitHub rule, for example `workflow_dispatch` [unverified]. The proxy blocked `docs.github.com`.

### Sketch (not run)

```yaml
on:
  schedule:
    - cron: "0 6 * * *"
permissions:
  contents: read
  id-token: write
jobs:
  pin:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@<sha>
        with:
          persist-credentials: false
      - uses: aws-actions/configure-aws-credentials@<sha>
        with:
          role-to-assume: <role ARN>
          aws-region: <region>
      - name: Write the new pin
        run: |
          rv=$(aws ssm get-parameter --query Parameter.Value --output text \
            --name /aws/service/eks/optimized-ami/1.37/amazon-linux-2023/x86_64/nvidia/recommended/release_version)
          sed -i -E "s/al2023@v[0-9]{8}/al2023@v${rv##*-}/" <path of the EC2NodeClass>
      # Then commit, push and open the PR with gh and PIN_PR_TOKEN, as in publish-sandbox-image.yaml.
```

### A smaller variant with no AWS credentials

- The same workflow can read the latest tag from the GitHub releases API, for example with `gh release view --repo awslabs/amazon-eks-ami --json tagName` [inference]. This needs no AWS role.
- It does not show if the AMI is in your Region. Section 1 shows that Karpenter reads the Region parameter [inference].

## 4. Rollout after merge

- Flux applies the changed `EC2NodeClass` [inference].
- `amiSelectorTerms` has the tag `hash:"ignore"` [src] (KA`pkg/apis/v1/ec2nodeclass.go`). Thus a pin change does not cause the static `NodeClassDrift` [inference].
- Karpenter resolves the new alias to new AMI IDs in `status.amis`. `isAMIDrifted` compares the image ID of each NodeClaim with the AMIs for its instance type. When the ID is not in the list, the reason is `AMIDrift` [src] (KA`pkg/cloudprovider/drift.go`).
- Budget fields [src] (KS`pkg/apis/v1/nodepool.go`):

  | Field | Rule |
  |---|---|
  | `reasons` | `Underutilized`, `Empty`, `Drifted`, `Unhealthy`. With no value, the budget applies to all reasons. |
  | `nodes` | An integer or a percent, for example `"0"`, `"1"` or `"10%"`. Default `10%`. Required in a budget. Karpenter rounds a percent up. |
  | `schedule` | Cron syntax, in UTC. No time zones. Required with `duration`. |
  | `duration` | Hours and minutes only, for example `"10h"` or `"1h30m"`. Required with `schedule`. |

- With no budgets, the NodePool has one budget of `10%` [src]. When more than one budget is active, Karpenter uses the most restrictive value [src]. A budget with a bad cron value fails closed: it allows 0 disruptions [src].
- A budget with `schedule` and `duration` is active only in its window. Outside the window it does not limit [src]. Thus `{reasons: [Drifted], nodes: "0", schedule: "0 8 * * 1-5", duration: "10h"}` stops drift replacement from 08:00 to 18:00 UTC on workdays [inference].
- `terminationGracePeriod` lets a drifted node drain past blocking PDBs and the `karpenter.sh/do-not-disrupt` annotation [src] (same file). `expireAfter` defaults to `720h` [src].
- The measured drift roll on KWOK is in [karpenter-kwok-k3s](karpenter-kwok-k3s.md).

## 5. Gate before merge

- Renovate `minimumReleaseAge`: "Time required before a new release is considered stable." [src] (R`lib/config/options/index.ts`). With `github-releases`, the age starts at `publishedAt` (section 1) [src].
- Renovate `ignoreTests`: "Set to `true` to enable automerging without tests." [src] (same file). Thus by default, automerge waits for the branch checks [inference].
- Renovate `platformAutomerge` "Controls if platform-native auto-merge is used." [src] (same file).
- A GitHub ruleset or branch protection that requires a check also gates a human merge [inference].

Can auto-merge be safe here [inference]:

- A CI check can check the manifest, for example with the manifest diff of this repo. It can check that the versioned SSM parameter exists in the Region, with an AWS role.
- A CI check cannot boot a GPU node, load the driver and run a pod. Only a cluster can test that.
- In this repo, a merge to `main` goes through Flux to the cluster. No test cluster comes first.
- The release notes can carry a known issue. For example, the toolkit 1.20.2-1 can stop GPU pods with `hostUsers: false` (see [gpu-inference-stack](gpu-inference-stack.md)). A human must read the notes.
- Thus do not auto-merge in this repo. Auto-merge is safe only when a test environment applies the PR first and a check reads its result.

## 6. Recommendation (not a decision)

Today: the lab uses `al2023@latest` (ADR 0014) and starts a new cluster each day. It needs no bot. Add a bot only when the pin comes.

For the pin: use Renovate with a regex manager, the `github-releases` datasource, `loose` versioning, `minimumReleaseAge` and no automerge. The reasons:

1. It needs no AWS credentials. The tag is the same string as the alias version.
2. Renovate is an upstream tool. It keeps one PR, rebases it and closes it when a newer release replaces it [unverified]. A custom workflow must do this itself.
3. `minimumReleaseAge` gives a wait from the release time with one line.
4. The repo already had a Renovate workflow and a token (commit `bf21951`). It can come back with the same Bitwarden secret.

Simpler choice: the scheduled workflow with the GitHub releases API (section 3). It reuses `PIN_PR_TOKEN` and the `gh` steps of `publish-sandbox-image.yaml`, and adds no tool config. It has no `minimumReleaseAge`. You write the wait yourself.

Use the SSM workflow only when you want the Region truth before the PR. It adds an AWS OIDC role.

| Option | Credentials | Moving parts | Cost | Human review |
|---|---|---|---|---|
| Renovate regex manager + `github-releases` | A GitHub token that is not the `GITHUB_TOKEN` | `renovate.json`, a Renovate workflow, a token | Actions minutes [inference] | Renovate PR with the new tag. Read the release notes. |
| Renovate `aws-machine-image` | GitHub token and AWS keys or a role with `ec2:DescribeImages` | As above, plus an AWS role. The manifest pins AMI IDs per Region. | Actions minutes [inference] | PR with AMI IDs. Harder to read. |
| Workflow + SSM parameter | GitHub token (PAT or App) and an AWS OIDC role with `ssm:GetParameter` | One workflow, one IAM role and trust policy, `sed`, `gh` | Actions minutes. SSM price [unverified] | PR from the workflow. Read the release notes. |
| Workflow + GitHub releases API | GitHub token (PAT or App) | One workflow, `sed`, `gh` | Actions minutes [inference] | Same as above |

## Earlier Renovate setup in this repo

- `git log --all -- renovate.json renovate.json5 .github/renovate.json .github/renovate.json5` shows three commits [repo]:
  - `bf21951` (#452): added `renovate.json` and `.github/workflows/renovate.yaml`. Renovate ran after each image publish and pinned the digest in `compose.yaml`. The token was `RENOVATE_TOKEN` from Bitwarden.
  - `ced1c30` (#466): corrected a `matchPackageNames` rule that mixed `*` with a `!` pattern.
  - `276c1f0` (#467): removed `renovate.json` and `renovate.yaml`. The tag of that image is a git tree sha. Renovate cannot order such tags, so it found no update. The publish workflow now opens the pin PR with `PIN_PR_TOKEN` (the same Bitwarden secret).
- That reason does not apply to the AMI pin. The AMI tags have a date order [inference].

## Gaps

- I did not run the Renovate config or the workflow sketch. The sandbox has no AWS credentials and no `act`.
- I did not read the Renovate docs, the GitHub docs or the Karpenter docs. The proxy refused the hosts.
- I did not read the live SSM values or check when the parameter of a release reaches each Region, compared with the GitHub release time.
- I did not check `regex` versioning or the time that `github-tags` uses.
- The note `eks-gpu-ami-family.md` on the branch `research/eks-gpu-ami` has the driver table of the releases. It is not on `main`, so this note does not link it.
