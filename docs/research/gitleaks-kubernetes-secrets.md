# gitleaks and plain Kubernetes Secrets

Question: Does the gitleaks hook of the root `prek.toml` stop a commit of a plain Kubernetes `Secret`? Do we need a separate check (`k8s-no-plain-secret`) for the manifests of `code/gpu-inference/`?

Source: read on 2026-12-24. The gitleaks source at tag `v8.30.1`: `cmd/generate/config/rules/kubernetes.go`. Spikes in the agent sandbox with gitleaks 8.30.1 and the `.gitleaks.toml` of this repo. Mode 1: `gitleaks dir` on single files. Mode 2: the exact entry of the prek hook (`gitleaks git --pre-commit --staged --redact --verbose`) on staged files in a scratch git repo.

Related: [kubernetes-manifest-harness](kubernetes-manifest-harness.md): the checks of the add-on manifests. This note adds the secret check.

Evidence tags: **[primary]** means the gitleaks source. **[measured]** means a spike result. **[repo]** means a file in this repo. **[inference]** means a conclusion from primary facts that we did not test.

## Answer

1. **gitleaks stops some plain Secrets, not all.** The default rule `kubernetes-secret-yaml` finds a `kind: Secret` with base64 values under `data:`. It does not find `stringData:`. It does not find a `data:` key that is more than about 200 characters after `kind: Secret`.
2. **A Helm-rendered Secret is the high risk.** Helm adds about six labels to `metadata`. Then `data:` is too far from `kind: Secret`, and the rule does not match. Only a generic rule can then find the value, and only when the key name is a keyword such as `password`.
3. **So a separate check is necessary** for `rendered.yaml`. gitleaks alone does not stop a plain Secret in the add-on manifests [inference].

## The rule `kubernetes-secret-yaml`

| Claim | Source |
|---|---|
| The rule matches `kind: secret` (case-insensitive, optional quotes), then up to 200 characters, then `data:`. It also matches the opposite order. | [primary] https://github.com/gitleaks/gitleaks/blob/v8.30.1/cmd/generate/config/rules/kubernetes.go |
| After `data:`, it looks up to 100 characters for `key: value`, where the value is 10 or more base64 characters, a Helm template (`{{ ... }}`) or an empty string. | [primary] same file, `dataPat` |
| The pattern is `\bdata:`. In `stringData:` the letters `g` and `D` have no word boundary between them, so `stringData:` does not match. | [primary] same file, `dataPat` [inference: regex word boundary] |
| An allowlist removes empty values and Helm templates. A second allowlist removes a match that crosses a `---` document line. | [primary] same file, `Allowlists` |
| The rule reads only files that end in `.yaml` or `.yml`. | [primary] same file, `Path` |
| The upstream test cases put `stringData:` only in a `SopsSecret`, as a case that must not match. No test case has a `kind: Secret` with `stringData:`. | [primary] same file, `fps` |
| `.gitleaks.toml` of this repo extends the default rules (`useDefault = true`) and adds the rule `aws-account-id`. | [repo] `.gitleaks.toml` |

## Spike results

The same results came from `gitleaks dir` and from the staged prek entry [measured].

| Manifest | Exit code of the prek entry | Rules that matched |
|---|---|---|
| `kind: Secret`, short `metadata`, `data:` with a base64 value under the key `password` | 1 | `kubernetes-secret-yaml`, `generic-api-key` |
| `kind: Secret`, short `metadata`, `data:` with a base64 value under the key `conn` | 1 | `kubernetes-secret-yaml` |
| `kind: Secret` with a GitHub token in `stringData:` | 1 | `github-pat` |
| `kind: Secret` with a 7-character password in `stringData:` | 0 | none |
| `kind: Secret` with a 21-character mixed password in `stringData:` | 0 | none |
| `kind: Secret` with SOPS `ENC[...]` values | 0 | none (correct) |
| `kind: Secret`, six Helm labels in `metadata`, `data:` with a base64 value under the key `password` | 1 | `generic-api-key` only |
| `kind: Secret`, six Helm labels in `metadata`, `data:` with a base64 value under the key `conn` | 0 | none |

## Consequences for gpu-inference

- The add-on hooks of `kubernetes-manifest-harness` scan `rendered.yaml`, the output of `kustomize build --enable-helm`. That file has the Helm labels, so `kubernetes-secret-yaml` does not match its Secrets [inference].
- A plain regex hook (`deny-pattern`) on `^kind: Secret$` in `rendered.yaml` stops each plain Secret, with no window limit [inference]. It does not read the value, so it also stops an empty Secret that a chart creates. Such a Secret then needs a decision from the owner.
