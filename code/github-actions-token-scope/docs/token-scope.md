# Tokens in GitHub Actions: step output, not job env

## The idea

- A vault action can put a token in the job environment. Then each later step of the job gets it. No step has to ask.
- A step output is different. Only a step that names the output gets the token.
- GitHub masks the exact value in the log. It does not mask the base64 of the value. The [hardening guide](https://docs.github.com/en/actions/reference/security/secure-use) says: "automatic redaction is not guaranteed".
- The limit: the token is still in the memory of the runner. A step output stops the cheap read. It does not stop code that reads that memory.

## The picture

![The token in the job env against the token in a step output](diagrams/token-scope.svg)

In the first job, each later step has the token. A later step can print it in base64, and the mask does not hide it. In the second job, only the named step has the token.

## The flow

The Bitwarden step gets one token from Bitwarden. The pin PR step uses it.

```mermaid
sequenceDiagram
    participant B as Bitwarden
    participant S1 as pin_token step
    participant R as runner
    participant S2 as pin PR step
    participant S3 as any other step
    S1->>B: ask for the secrets by ID
    B-->>S1: the values
    S1->>R: write the values to GITHUB_OUTPUT
    R->>S2: steps.pin_token.outputs.PIN_PR_TOKEN as an env value
    R-->>S3: nothing
```

The `pin_token` step is `bitwarden/sm-action`. With `set_env: false` it writes each value to the file in `$GITHUB_OUTPUT` only. The runner reads that file when the step ends. It files the values under the `id` of the step, here `pin_token`.

The pin PR step writes `${{ steps.pin_token.outputs.PIN_PR_TOKEN }}` in its `env:`. The runner puts the value in that step. A step that does not write the expression has no `GH_TOKEN` variable.

With `set_env: true` the action also writes each value to `$GITHUB_ENV`. The runner then adds it to the environment of every later step.

## The demo

`.github/workflows/demo-token-scope.yaml` has two jobs with the same dummy token. The first job writes it to `$GITHUB_ENV`. The second job writes it to `$GITHUB_OUTPUT`. A later step runs two lines:

```shell
echo "[$TOKEN]"
echo "[$(printenv TOKEN | base64)]"
```

Expected log lines:

```text
with-env      [***]
with-env      [ZGVtby10b2tlbi0xMjMK]
with-output   []
with-output   []
```

The lines come from a local shell run, with the masking added by hand. Check them in the log of the workflow.

## Lifetimes

- In Bitwarden: until you rotate the secret.
- In the runner: until the job ends. A GitHub-hosted runner is a new VM for each job, and GitHub destroys it after the job.
- The personal access token: until its expiry date. Set one.

## Why the design looks like this

- `set_env: false`: the token goes only to the step that needs it.
- `id: bws`: the runner files the outputs of a step under its `id`.
- Tokens from Bitwarden: the repo keeps one GitHub secret, `BWS_ACCESS_TOKEN`.
- `PIN_PR_TOKEN` is not the `GITHUB_TOKEN`: a PR from the `GITHUB_TOKEN` does not start CI.
- `GHCR_PUSH_TOKEN` is not the `GITHUB_TOKEN`: the package is not open to it.
- The workflow pins each action to a full commit SHA: a moved tag cannot change the code that gets the tokens.

## What this does not stop

In March 2025, the action `tj-actions/changed-files` read secrets from the memory of the runner process and printed them in the log, encoded in base64. The [advisory](https://github.com/advisories/GHSA-mrrh-fwg8-r2c3) is CVE-2025-30066. Scoping a token does not stop code that does this. A token with one repo, the least rights and an expiry date limits the damage.

## Where each part is in the repo

- [`publish-sandbox-image.yaml`](https://github.com/raghav19/engineersdaybook/blob/fb8a6d9b/.github/workflows/publish-sandbox-image.yaml): the workflow that used the pattern. The repo does not have it now.
- [`demo-token-scope.yaml`](../../../.github/workflows/demo-token-scope.yaml): the demo.
- [`bitwarden/sm-action`](https://github.com/bitwarden/sm-action/blob/1238aae8fc64b212641190a9227c8a734ab1a793/src/main.rs): the source at the pinned SHA. `set_secret` writes each value to the output file, also when `set_env` is false.
