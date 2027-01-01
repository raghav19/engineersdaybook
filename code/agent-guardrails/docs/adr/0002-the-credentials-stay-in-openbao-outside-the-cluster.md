---
status: accepted
---

# The credentials stay in OpenBao, outside the cluster

OpenBao runs on the laptop as a system service with its own Linux user. It keeps the private key of the GitHub App and the secret of Dex. For each person it makes a GitHub token that lives 1 hour. Only this token goes to the cluster.

OpenBao opens itself at the start with its `static` seal. The TPM chip of the laptop encrypts the key file, so a copy of the disk does not open OpenBao.

## Why

The controller of agentgateway can read each Secret in the cluster. So a key that lives long must not be a Secret. A stolen GitHub token works for 1 hour, for one repo, with the rights of one person.

## Rejected

- **Bitwarden first, OpenBao later.** Bitwarden only stores a secret. The app key would then go to the cluster.
- **The GitHub generator of External Secrets Operator.** It needs the app key as a Secret in the cluster.
- **OpenBao in the cluster.** An admin of the cluster could then read its storage and its memory. Each `cluster-down` would also delete it.
- **A personal token of GitHub.** It lives long, and the person is the author of each pull request. Then that person cannot approve it.
- **You type the unseal key after each start.** Nothing works until you do.

## Consequences

- The laptop has one more service to install and to update.
- A merge must change two places: Flux changes the gateway, and `just grants-apply` changes OpenBao. If one of them is late, the call fails.
- Root on the laptop can open OpenBao.
- When the TPM or the laptop breaks, the storage is lost. You then make a new app key and a new secret for Dex in GitHub, so no backup is necessary.
- The login of Claude is not in OpenBao. Each person signs in with the normal login of Claude Code.

## What was tested

OpenBao v2.7.4 with `vault-plugin-secrets-github` v2.4.0 passed on 2027-01-01, with a fake key and a fake GitHub. The [results](https://github.com/raghav19/engineersdaybook/issues/878#issuecomment-8286928752) are in the issue. The key file from the TPM and the real GitHub are not tested yet.
