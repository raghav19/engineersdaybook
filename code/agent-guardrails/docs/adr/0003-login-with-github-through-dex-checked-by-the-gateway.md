---
status: accepted
---

# Each person signs in with GitHub through Dex, and the gateway checks the login

A person signs in with GitHub one time in 30 days. Dex runs in the cluster, asks GitHub who the person is, and signs the login token. This token is a JWT that lives 15 minutes, and Claude Code renews it. The gateway checks the signature with its JWT policy on each call to an MCP server.

The GitHub ID in the token says who the person is. The GitHub name is only a label.

## Why

Without a login, each program on the laptop could use the GitHub token of the gateway. So the login comes before the first credential. The people already have a GitHub account, so no new password is necessary. Claude Code can do this login itself, because it is the standard login of MCP.

## Rejected

- **Keycloak.** It fits when many people need groups or an admin page. Here the token needs only the identity. Dex needs no separate database.
- **GitHub directly, with no Dex.** GitHub gives an app an opaque access token and not a signed JWT. The JWT policy cannot check it, and Claude would hold a real GitHub credential.
- **Only the start script checks the login.** The check would then depend on trust in the laptop.
- **The GitHub name as the identity.** A name can change, and a different person can take the old one.

## Consequences

- Dex needs a GitHub OAuth app. Its secret stays in OpenBao ([ADR 0002](0002-the-credentials-stay-in-openbao-outside-the-cluster.md)).
- Claude can read the login token. The token says only who the person is, and the gateway decides what the person can do.
- Dex keeps its state in the cluster. After `cluster-down`, each person signs in again.
- At each renewal, Dex asks GitHub for the user again. So the renewal fails when GitHub does not answer.

## What is not tested

- The sign-in from a browser on the laptop to Dex in k3d on rootless Podman.
- Two sessions that renew the login at the same time. Dex changes the refresh token at each renewal, so one session can lose its login.

The renewal itself passed with Dex v2.46.1 on 2027-01-01, without a cluster.
