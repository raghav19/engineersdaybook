---
status: accepted
---

# A sidecar in Compose gets the tokens

The service `secrets` in `compose.yaml` gets the tokens of the proxy. It replaces `init.sh`, `gh-app-token.sh`, the service `secrets-cleanup` and the systemd timer.

## Decision

- **The sidecar does the work.** `bws run` gets the secrets and gives them to `secrets.sh` as variables. The script makes the CA, writes one file for each token, and gets a new GitHub token each 30 minutes.
- **The tokens are in a tmpfs volume.** Docker deletes the content when no container uses the volume. The sidecar and the proxy have the same uid, and only that uid can open the volume. So no ACL is necessary.
- **The host does what a container cannot do.** `initialize.sh` has three steps: decrypt the Bitwarden access token, copy the public CAs of the k3d clusters, and check the version of BuildKit.
- **No image of our own.** The sidecar runs the agent image. Compose mounts the official image of the Bitwarden CLI into it.

## Why

- **One place.** Compose shows the order of the start, the owner of each file and each mount.
- **A hard kill leaves no token.** With `secrets-cleanup`, the files stayed until the next clean stop or a reboot.
- **No host uid in a script.** The same files work on rootful and rootless Docker.

## Considered options

- **A container that gets the tokens and exits.** The volume is empty when the proxy starts, because no container uses it between the two. The GitHub token also needs a timer on the host.
- **iron-proxy reads Bitwarden.** Version 0.65.0 has no such source.
- **A systemd service on the host.** The owner wants one tool, Compose. Docker and Compose cannot read a systemd credential.
- **The GitHub CLI for the token.** `gh` 2.106.0 cannot make a token of a GitHub App. An extension of a third party can, but it gets the private key.

## Consequences

- A new k3d cluster has a new CA. Restart the sandbox after `k3d cluster create`.
- The Bitwarden access token is in RAM in clear text, in `$XDG_RUNTIME_DIR/sandbox-bws-token`, until a reboot. Only your user and root can open the folder. Your user could already decrypt the token at each time.
- The sidecar mounts the access token, keeps the secrets in its memory, and has a direct way to the Internet. The agent has no route to it. The proxy does not mount the access token.
- Only `devcontainer up`, VS Code and Zed run `initialize.sh`. After a reboot, `docker compose up` alone fails.

Tracking issue: #826.
