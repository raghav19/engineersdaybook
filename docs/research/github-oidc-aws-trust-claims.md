# GitHub Actions OIDC and the AWS role trust: the claims that IAM can check

Question: Which claims of a GitHub Actions OIDC token can an AWS role trust policy check? How do the `aud` and `sub` claims work, and how can a repository change `sub`? For the CI role of the GPU inference lab (`code/gpu-inference/`, ADR 0015). The owner moved the CI role out of Phase 1 to decide the trust first.
Source: [GitHub OIDC reference](https://docs.github.com/en/actions/reference/security/oidc), [IAM condition keys reference](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_iam-condition-keys.html), [`aws-actions/configure-aws-credentials` `action.yml`](https://github.com/aws-actions/configure-aws-credentials/blob/main/action.yml) (latest release v6.3.2). All read on 2026-12-11.
Related: [terraform-saved-plan-oci-artifact](terraform-saved-plan-oci-artifact.md): it uses these claims for a plan role (`pull_request`) and an apply role (environment and `ref`) of a saved-plan flow.

Evidence tags: [doc] a page that was opened. [inference] a conclusion from the facts above it.

## The `sub` claim

| Job | Default `sub` | Evidence |
|---|---|---|
| Uses an environment | `repo:<org>/<repo>:environment:<name>` | [doc] GitHub |
| Runs on a branch, no environment | `repo:<org>/<repo>:ref:refs/heads/<branch>` | [doc] GitHub |
| Runs for a pull request, no environment | `repo:<org>/<repo>:pull_request` | [doc] GitHub |

- A repository can change the `sub` template with `PUT /repos/{owner}/{repo}/actions/oidc/customization/sub`. The body lists the claims in `include_claim_keys`, for example `["job_workflow_ref"]`. `use_default: true` sets the default format again. [doc] GitHub
- GitHub says: create the matching condition in the cloud provider before you change the template, or the tokens of new jobs can fail. [doc] GitHub

## The `aud` claim

- GitHub sets `aud` to the URL of the repository owner by default. A job can ask for another audience with `core.getIDToken(audience)`, and an action can take it as an input. [doc] GitHub
- `configure-aws-credentials` has the input `audience`, with the default `sts.amazonaws.com`. [doc] `action.yml`
- So a custom audience, for example `gpu-inference-ci`, needs the same value in three places. They are the `audience` input of the workflow, the client ID list of the IAM OIDC provider and the `aud` condition of the trust policy. [inference]

## The claims that IAM can check

- `token.actions.githubusercontent.com:aud` and `:sub` are the standard keys. AWS gives this trust policy as an example: `StringEquals` on `aud = sts.amazonaws.com` and on `sub = repo:<org>/<repo>:ref:refs/heads/<branch>`. [doc] IAM
- The GitHub tab of the IAM page lists more keys: `actor`, `actor_id`, `job_workflow_ref`, `repository`, `repository_id`, `repository_owner_id`, `ref`, `environment`, `workflow` and `enterprise_id`. They are not available in the session. [doc] IAM
  - `ref`: "Use this to limit access based on specific branches, such as allowing only `main`". [doc] IAM
  - `environment`: "If the environment claim is included in your trust policy, an environment must be configured and provided in the GitHub workflow." [doc] IAM
  - `job_workflow_ref` applies only to a job that uses a reusable workflow. [doc] IAM and GitHub
- The token also carries `event_name`, `workflow_ref`, `runner_environment` and more. The IAM page does not list them as keys. [doc] GitHub, IAM

## What this means for the lab

- With the environment in `sub`, GitHub checks the rules of the environment (a reviewer, the allowed branches) before the job gets a token. IAM then trusts only jobs that passed those rules. [inference]
- With the `ref` key, IAM itself refuses a token from any branch other than `main`. It does not depend on the branch rule of the environment. [inference]
- A custom `aud` stops a token made for another purpose from assuming the role. [inference]
- Open for the owner: which of `sub` (environment), `ref`, `repository` and a custom `aud` the CI role uses. The handoff `code/gpu-inference/docs/handoff/gpu-inference-phase1-review-2026-12-11.md` tracks it.
