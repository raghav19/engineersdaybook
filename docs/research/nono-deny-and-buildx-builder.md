# nono deny rules and a buildx builder for the shell

Question: can the sandbox give your shell a `docker buildx` builder, and keep the agents in nono away from it and from the docker config?
Source: tests in the running agent container on 2026-12-09, with nono 0.83.0 (`nono profile schema`, `nono profile groups deny_credentials`, `nono profile validate`, `nono why`). The image config of `moby/buildkit:v0.35.1-rootless` (`crane config`). The Docker apt index for Debian trixie: https://download.docker.com/linux/debian/dists/trixie/stable/binary-amd64/Packages
Related: [nono-docker-socket-block](nono-docker-socket-block.md): the final design is host BuildKit through the buildx remote driver, not this builder. That note shows that the nono socket check is a seccomp notifier, not Landlock, with a proven race.
Related: [remote-buildkit-for-agent-sandbox](remote-buildkit-for-agent-sandbox.md): the rootless BuildKit flags and the `remote` driver. This note adds the nono side.
Related: [agent-sandbox-nono-for-claude](agent-sandbox-nono-for-claude.md): the nono profile. This note adds `filesystem.deny`.

## Answer

Yes. Rootless BuildKit in its own container shares only its Unix socket. The nono profile denies the socket folder and both docker config folders. nono also refuses the connect, because the profile grants no Unix socket there. That refusal is a seccomp notifier, not Landlock: [nono-docker-socket-block](nono-docker-socket-block.md). The user did not keep this design: see `.devcontainer/docs/adr/0005-docker-socket-for-your-shell.md`.

## Facts

- The profile schema has `filesystem.deny`: "Paths denied filesystem access. Denies apply regardless of other allow rules." On Linux it covers "only paths present at start time". [doc] `nono profile schema`
- The group `deny_credentials` is "Required: yes". It denies `~/.docker`, `~/.kube`, `~/.ssh`, `~/.aws` and more. So the agents could not read `~/.docker/config.json` before this change. [measured] `nono profile groups deny_credentials`, and `nono why --self --path ~/.docker/config.json` in a Claude session gave `filesystem_deny`.
- With `"deny": ["$HOME/.docker", "$HOME/.config/docker", "/run/buildkit"]`, `nono profile validate` says `valid`. `nono why` gives `filesystem_deny` for each path under them. For `--unix-socket /run/buildkit/buildkitd.sock` it gives `unix_socket_not_granted`. [measured]
- `nono run` does not start inside a nono session: the audit folder is denied. Test the profile from your shell. [measured]
- The image `moby/buildkit:v0.35.1-rootless` runs as `1000:1000` with the entrypoint `rootlesskit buildkitd`. Its volume is `/home/user/.local/share/buildkit`. Its default socket is `unix:///run/user/1000/buildkit/buildkitd.sock`. [measured] `crane config`
- `v0.35.1-rootless` is the latest rootless tag on 2026-12-09. Its digest is `sha256:7d02292556e66feea6d2d89b7ec143503b57e4f59a4efc6b7ece8547e4d3e5be`, the same as the pin that commit `bcc6989` removed. [measured] `crane ls`, `crane digest`
- The newest Debian trixie packages are `docker-ce-cli` `5:29.10.1-1~debian.13~trixie` and `docker-buildx-plugin` `0.39.1-1~debian.13~trixie`. [measured] apt index
- The proxy refuses `index.docker.io`. `crane` works with `registry-1.docker.io/<repo>`. [measured]
- `~/.docker` is a tmpfs since #537. VS Code writes its credential helper there at each attach, and the helper is in the tmpfs `/usr/local/bin`. A `config.json` in the home volume would keep a `credsStore` whose helper is gone after a restart. [repo] `compose.yaml`, commit `9be4d06`. [inference] for the `credsStore` effect.

## Not checked

- Rootless BuildKit on `runc` on this host with only `seccomp=unconfined`, `apparmor=unconfined` and `--oci-worker-no-process-sandbox`. The BuildKit docs list these flags. The sandbox has no Docker CLI on the host side.
- Whether VS Code writes its credential helper to `DOCKER_CONFIG` or only to `~/.docker`.
