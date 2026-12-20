# Host files for rootless Docker on Arch

Question: Which unit names does the AUR package `docker-rootless-extras` ship? What is the exact `Delegate=` line in the Docker docs? Does the rootless daemon still read `host-gateway-ip` in `daemon.json`? Which variables of `dockerd-rootless.sh` set the network driver, the host loopback and the RootlessKit flags?
Source: read on 2026-12-20. AUR `docker-rootless-extras` `29.10.2-1` through the GitHub mirror `archlinux/aur`, branch `docker-rootless-extras`: `PKGBUILD`, `docker.socket`, `99-docker-rootless.conf`, `docker-rootless-extras.install`. The proxy blocked `aur.archlinux.org`. docker/docs `main` at `093ee5b`: `content/manuals/engine/security/rootless/tips.md`. moby/moby `master` at `a59bf47`: `contrib/dockerd-rootless.sh`, `contrib/dockerd-rootless-setuptool.sh`. moby/moby `master` on 2026-12-20: `daemon/config/config.go`.
Related: [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): this note adds the unit names, the `Delegate=` line and the `host-gateway-ip` migration to its host prerequisites.

Evidence tags: [doc] upstream docs, [src] upstream source, [inference] our conclusion.

## Answer

- The AUR package installs `/usr/bin/dockerd-rootless.sh`, `/usr/lib/systemd/user/docker.service`, `/usr/lib/systemd/user/docker.socket` and `/usr/lib/sysctl.d/99-docker-rootless.conf`. [src] `PKGBUILD`
- The package makes `docker.service` from the unit in `dockerd-rootless-setuptool.sh`. It removes the `Environment=PATH=` line. The unit has `Delegate=yes`, `Type=notify` and `WantedBy=default.target`. It has no socket activation. [src] `PKGBUILD`, `dockerd-rootless-setuptool.sh`
- `docker.socket` listens on `%t/docker.sock` with mode `0660`. The install message of the package says to enable `docker.socket`. [src] `docker.socket`, `docker-rootless-extras.install`
- The Docker docs enable `docker.service` (`systemctl --user enable docker`) and do not name a socket unit. [doc] `tips.md`
- `99-docker-rootless.conf` sets `kernel.unprivileged_userns_clone=1`. The install script runs `sysctl --system`. [src]
- The package depends on `docker>=1:29.5.0`, `rootlesskit>=3.0.0` and `sh`. `slirp4netns` is optional. [src] `PKGBUILD`
- The Docker docs give this file for all controllers: `/etc/systemd/system/user@.service.d/delegate.conf` with `[Service]` and `Delegate=cpu cpuset io memory pids`. Then `sudo systemctl daemon-reload`. By default, systemd delegates only `memory` and `pids`. [doc] `tips.md` "Limiting resources"
- The rootless daemon reads `~/.config/docker/daemon.json`. [doc] `tips.md`
- `host-gateway-ip` is a legacy key. The daemon migrates it to `host-gateway-ips`, a list. Both keys work. [src] `config.go` (`migratedNamedConfig`, `migrateHostGatewayIP`)
- `dockerd-rootless.sh` reads `DOCKERD_ROOTLESS_ROOTLESSKIT_NET`, `DOCKERD_ROOTLESS_ROOTLESSKIT_DISABLE_HOST_LOOPBACK` and `DOCKERD_ROOTLESS_ROOTLESSKIT_FLAGS`. `false` for the host loopback removes `--disable-host-loopback`. The script puts `--detach-netns` before `DOCKERD_ROOTLESS_ROOTLESSKIT_FLAGS`, because `DOCKERD_ROOTLESS_ROOTLESSKIT_DETACH_NETNS` is `true` by default. [src] `dockerd-rootless.sh`

## Not checked

- No step ran on the host. The unit names are from the `PKGBUILD`, not from `pacman -Ql`.
- If `dockerd` without `-H fd://` uses the socket of `docker.socket`. [inference] The setup enables `docker.service` and does not use the socket unit.
