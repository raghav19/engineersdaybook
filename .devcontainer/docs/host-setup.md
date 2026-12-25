# Host setup for rootless Docker

> Rootless Docker is on hold (#797). Keep rootful Docker. These steps do not know the proxy on the host: [ADR 0008](adr/0008-iron-proxy-on-the-host.md).

Do these steps one time, on the host, in your main checkout. The host is Arch Linux (Omarchy) with a systemd user manager. The reasons for the move are in [ADR 0006](adr/0006-rootless-docker.md).

## The idea

- The Docker daemon runs as your user, not as root. A container escape lands on a subuid that owns no host file.
- A fixed subuid range gives each container uid a fixed host uid. A host file can then hold a plain number.
- The proxy reaches the k3s API on the host loopback, at `172.16.0.2`.
- Each host setting is a file in `.devcontainer/host/`. You copy one file to `/etc`. You link the other files into `~/.config`.

## The cast

On the host, owned by root:

- `/etc/systemd/system/user@.service.d/delegate.conf`: gives the cgroup controllers `cpu`, `cpuset`, `io`, `memory` and `pids` to your user manager.
- `/etc/subuid` and `/etc/subgid`: hold the range `100000-165535` for your user.

On the host, owned by your user:

- `docker.service`: the user unit of the AUR package `docker-rootless-extras`. It runs `dockerd-rootless.sh`.
- `~/.config/systemd/user/docker.service.d/rootless.conf`: sets the network driver `slirp4netns`, opens the host loopback and sets the RootlessKit network `172.16.0.0/24`.
- `~/.config/docker/daemon.json`: the config of the rootless daemon. It sets `host-gateway-ip`.
- The Docker context `rootless`: points the `docker` CLI to the socket of your daemon.

### `daemon.json`

JSON has no comments, so this section explains the file.

- `host-gateway-ip` is the address of the name `host-gateway` in a container.
- `compose.yaml` points the name `kubernetes` of the proxy to `host-gateway`.
- `172.16.0.2` is the host loopback in the network of `rootless.conf`. k3s listens there on port 6443.
- The value must match `--cidr=172.16.0.0/24` in `rootless.conf`. With `slirp4netns`, the host loopback is at the address `.2` of that network.

## Steps

Do the steps in this order. Each step has a command and a check.

### 1. Check the kernel

```shell
sysctl kernel.unprivileged_userns_clone
stat -fc %T /sys/fs/cgroup
```

Check: the first command prints `kernel.unprivileged_userns_clone = 1`. The second command prints `cgroup2fs`, which is cgroup v2.

### 2. Install the packages

```shell
sudo pacman -S --needed docker docker-compose docker-buildx rootlesskit slirp4netns
yay -S docker-rootless-extras
```

`docker-rootless-extras` is in the AUR. Use your AUR helper. The example uses `yay`.

```shell
pacman -Ql docker-rootless-extras
```

Check: the list has these files:

- `/usr/bin/dockerd-rootless.sh`
- `/usr/lib/systemd/user/docker.service`
- `/usr/lib/systemd/user/docker.socket`
- `/usr/lib/sysctl.d/99-docker-rootless.conf`, which sets `kernel.unprivileged_userns_clone=1`

The package `docker` has a system unit with the same name, `docker.service`. `systemctl --user` uses the user unit.

### 3. Set the subuid and subgid range

> **Warning:** rootless Podman keeps its store (`~/.local/share/containers/storage`) with the host uids of the old range. After the change, these files have host uids outside your range. Podman cannot use them, and only root can remove them. If you do not need the data, run `podman system reset` before this step.

Show the ranges of your user:

```shell
getsubids "$USER"
getsubids -g "$USER"
```

Each line is `<index>: <user> <start> <count>`. If each command prints only `0: <user> 100000 65536`, go to step 4.

Remove each range of your user. The last ID of a range is `start + count - 1`. Example for the range `200000 1000000`:

```shell
sudo usermod --del-subuids 200000-1199999 "$USER"
sudo usermod --del-subgids 200000-1199999 "$USER"
```

Add the fixed range:

```shell
sudo usermod --add-subuids 100000-165535 "$USER"
sudo usermod --add-subgids 100000-165535 "$USER"
```

Check: `getsubids "$USER"` and `getsubids -g "$USER"` each print one line, `0: <user> 100000 65536`.

[ADR 0006](adr/0006-rootless-docker.md) fixes the range. Container uid 1000 of the agent is then host uid `100999`. The BuildKit drop-in of #774 PR 4 holds this number, because a systemd unit cannot calculate a uid.

### 4. Copy the volumes out of the rootful store

The rootless daemon has its own store. Copy the volumes to files before you stop rootful Docker. The Compose project is `sandbox` (`name:` in `compose.yaml`). The volumes have fixed names: `sandbox-home` and `sandbox-cache`.

Stop the sandbox. Do not use `-v`: it removes the volumes.

```shell
docker compose -p sandbox down
```

Copy `sandbox-home` to a file:

```shell
mkdir -m 0700 ~/sandbox-move
docker run --rm \
  -v sandbox-home:/from:ro \
  -v "$HOME/sandbox-move:/to" \
  docker.io/library/debian:trixie-slim \
  tar --numeric-owner -C /from -cpf /to/sandbox-home.tar .
```

Check: `tar --numeric-owner -tvf ~/sandbox-move/sandbox-home.tar | head` shows the owner `1000/1000`.

The file holds the clone and the logins. Keep it in the folder with mode `0700`. Step 12 removes it.

`sandbox-cache` holds only tool caches. It can start empty: the tools fill it again. To keep it, do the same command with `sandbox-cache` in place of `sandbox-home`.

### 5. Stop rootful Docker

```shell
sudo systemctl disable --now docker.service docker.socket
sudo gpasswd -d "$USER" docker
```

Check: `systemctl is-enabled docker.service docker.socket` prints `disabled` two times. After the reboot of step 7, `id -nG` does not show `docker`.

The `docker` group gives root on the host, so you leave it. Keep `/var/lib/docker` until the checks of the last section pass. It is your way back to rootful Docker.

### 6. Turn on linger

```shell
sudo loginctl enable-linger "$USER"
```

Check: `loginctl show-user "$USER" --property=Linger` prints `Linger=yes`.

With linger, your user manager starts at boot and keeps the daemon after you log out.

### 7. Install the system drop-in

```shell
sudo install -D -m 0644 \
  .devcontainer/host/systemd/system/user@.service.d/delegate.conf \
  /etc/systemd/system/user@.service.d/delegate.conf
sudo systemctl daemon-reload
```

Then reboot. With linger, a logout does not restart your user manager.

Check:

```shell
cat /sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers
```

The output has `cpu`, `cpuset`, `io`, `memory` and `pids`.

The drop-in is a copy, not a link. A file in `/etc` that only root can change stays a root setting. A link to `/home` would let your user change a system unit.

### 8. Link the user files

```shell
mkdir -p ~/.config/systemd/user/docker.service.d ~/.config/docker
ln -s "$PWD/.devcontainer/host/systemd/user/docker.service.d/rootless.conf" ~/.config/systemd/user/docker.service.d/rootless.conf
ln -s "$PWD/.devcontainer/host/docker/daemon.json" ~/.config/docker/daemon.json
systemctl --user daemon-reload
```

If `ln` says that the file exists, compare the old file with the repo file. Then move the old file away.

Check: `systemctl --user cat docker.service` shows `rootless.conf` at the end, with the three `Environment=` lines.

After this step, git holds the user settings. The links follow the branch of your main checkout. To apply a change, run:

```shell
systemctl --user daemon-reload
systemctl --user restart docker.service
```

### 9. Start the daemon and select the context

```shell
systemctl --user enable --now docker.service
docker context create rootless --docker "host=unix://$XDG_RUNTIME_DIR/docker.sock"
docker context use rootless
```

The context stores a literal path. The shell expands `$XDG_RUNTIME_DIR` before Docker reads it.

Check: `docker context ls` shows `rootless *` with the endpoint `unix:///run/user/<uid>/docker.sock`.

The package also has `docker.socket`. This setup enables `docker.service`, as the Docker docs do. With linger, the daemon then starts at boot.

### 10. Check the daemon

```shell
docker info
```

Check these lines:

- `Security Options:` shows `rootless`.
- `Cgroup Driver: systemd` and `Cgroup Version: 2`.
- `Storage Driver:` is not `vfs` and not `fuse-overlayfs`. Write down the value for S6.
- No `WARNING` line about `cpu`, `cpuset`, `io`, `memory` or `pids`. Then the drop-in of step 7 works.

### 11. Log in to ghcr.io

The rootful and the rootless daemon use the same client config, `~/.docker/config.json`. The old login can still work. Pull the agent image. `<image>` is the `image:` value of the service `agent` in `compose.yaml`:

```shell
docker pull <image>
```

If a pull gets `unauthorized` or `denied`, log in again with the token of [Prerequisites](../README.md#prerequisites). Then pull again:

```shell
docker login ghcr.io -u <github-user>
```

Check: the pull completes with no error.

### 12. Restore the volumes

```shell
docker run --rm \
  -v sandbox-home:/to \
  -v "$HOME/sandbox-move:/from:ro" \
  docker.io/library/debian:trixie-slim \
  tar --numeric-owner -C /to -xpf /from/sandbox-home.tar
```

Root in a rootless container is your user. `tar` keeps the container uid 1000, which becomes host uid `100999`.

Check: `sudo ls -ln ~/.local/share/docker/volumes/sandbox-home/_data` shows the owner `100999`.

Compose did not create this volume, so `docker compose` shows a warning. The warning does not stop the start.

Remove the copy. A root container wrote it, so use `sudo`:

```shell
sudo rm -r ~/sandbox-move
```

## Check the sandbox on rootless Docker

These checks are the spikes S1 to S8 of [rootless-runtime-for-sandbox](../../docs/research/rootless-runtime-for-sandbox.md#open-questions-spike-on-the-host).

- Do the checks with the branch of #774 PR 5 checked out in your main checkout. `init.sh` needs the new uids before the sandbox starts.
- S3 also needs the BuildKit drop-in of #774 PR 4.
- Start the sandbox with `devcontainer up --workspace-folder .`.
- "In the sandbox" means a shell in the agent container, outside nono.

### S1. The Compose network

On the host:

```shell
docker network inspect sandbox_sandbox
```

Expected: `"Internal": true`, the subnet `10.200.0.0/29`, the option `com.docker.network.bridge.inhibit_ipv4`, the proxy at `10.200.0.2` and the agent at `10.200.0.3`.

In the sandbox:

```shell
curl -sS -m 5 -o /dev/null -w '%{http_code}\n' https://github.com
curl -sS -m 5 --noproxy '*' https://1.1.1.1
```

Expected: the first command prints an HTTP status, not `000`. It goes through the proxy at `10.200.0.2:18080`. The second command fails with `Network is unreachable`.

### S2. The k3s API

In the sandbox:

```shell
kubectl get ns
kubectl delete pod -n <namespace> <pod>
curl -sS -m 5 -o /dev/null -w '%{http_code}\n' http://kubernetes:9100/
curl -sS -m 5 -o /dev/null -w '%{http_code}\n' https://172.16.0.2:6443/api
```

Expected:

- `kubectl get ns` lists the namespaces.
- `kubectl delete pod` gets `403` from the proxy. This changes in #774 PR 7.
- The first `curl` prints `403`. The proxy refuses the path `/` on another host loopback port.
- The second `curl` prints `403`. The allowlist refuses the IP address.

The rules for `kubernetes` have no port limit. A listed path, for example `/metrics`, on another host loopback port can answer.

### S3. The BuildKit socket

On the host:

```shell
getfacl $XDG_RUNTIME_DIR/buildkit{,/buildkitd.sock}
```

Expected: the folder has `user:100999:--x`. The socket has `user:100999:rw-`.

In the sandbox:

```shell
mkdir -p ~/.cache/s3
printf 'FROM scratch\nCOPY Dockerfile /\n' > ~/.cache/s3/Dockerfile
docker build --output type=docker,dest=$HOME/.cache/s3.tar ~/.cache/s3
```

Expected: the build completes and writes `~/.cache/s3.tar`.

Then run `systemctl --user restart buildkit` on the host. Do the `getfacl` and the `docker build` again. Expected: the same ACLs, and the build completes.

### S4. nono

In the sandbox:

```shell
nono run --profile /run/sandbox/configs/nono-agent.json -- true
nono run --profile /run/sandbox/configs/nono-agent.json -- curl -sS --unix-socket /run/buildkit/buildkitd.sock http://localhost/
```

Expected: the first command exits with `0`. The second command fails with `Permission denied` (`EACCES`).

### S5. The limits

On the host, do the check of step 7 again.

In the sandbox:

```shell
cat /sys/fs/cgroup/memory.max /sys/fs/cgroup/memory.swap.max /sys/fs/cgroup/pids.max /sys/fs/cgroup/cpu.max
python3 -c 'b = bytearray(7 * 1024**3)'
echo $?
```

Expected: `6442450944`, `0`, `2048` and `800000 100000`. The kernel stops `python3` with `Killed`, and `echo` prints `137`.

### S6. The storage driver

On the host:

```shell
docker info
findmnt -no FSTYPE --target ~/.local/share/docker
```

Expected: `Storage Driver:` is not `vfs` and not `fuse-overlayfs`. `findmnt` prints `btrfs`.

### S7. The speed

Do these commands one time on rootful Docker before step 5, and write down the numbers. Then do them again on rootless Docker.

In the sandbox:

```shell
time herdr --version
time bash -lic true
cd ~/engineersdaybook
time git status
curl -sSL -o /dev/null -w '%{speed_download}\n' https://github.com/moby/buildkit/releases/download/v0.35.0/buildkit-v0.35.0.linux-amd64.tar.gz
```

Expected: `herdr --version` takes about 50 ms and `bash -lic true` about 70 ms ([ADR 0003](adr/0003-nono-on-runc.md)). `git status` and the download speed (bytes per second) are near the rootful numbers.

### S8. The editors

On the host:

```shell
docker context show
```

Expected: `rootless`. Then "Dev Containers: Reopen in Container" in VS Code attaches to the agent. Zed opens the same sandbox: [Edit in Zed](../README.md#edit-in-zed).

## Why the design looks like this

- **A file for each setting:** git shows each change, and a review covers it.
- **Copy to `/etc`, link into `~/.config`:** a root setting stays a root file. A user setting follows git.
- **The fixed range:** each host file holds a plain number ([ADR 0006](adr/0006-rootless-docker.md)).
- **`docker.service`:** the Docker docs enable the service. With linger, it starts at boot.
- **Copy only `sandbox-home`:** the tools fill `sandbox-cache` again.
- **`debian:trixie-slim` for `tar`:** it is the base of the agent image. GNU `tar` keeps the numeric owners.

## The names

- **Rootful store:** `/var/lib/docker`, the data of the root daemon.
- **Rootless store:** `~/.local/share/docker`, the data of your daemon.
- **Host loopback:** the host `127.0.0.1`. In a rootless container it is at `172.16.0.2`.
- **Subuid range:** the host uids that your user can map into a container.

## Where each part is in the repo

- [`host/systemd/user/docker.service.d/rootless.conf`](../host/systemd/user/docker.service.d/rootless.conf): the drop-in for `docker.service`.
- [`host/docker/daemon.json`](../host/docker/daemon.json): the daemon config.
- [`host/systemd/system/user@.service.d/delegate.conf`](../host/systemd/system/user@.service.d/delegate.conf): the cgroup delegation.

## What comes next

- [ADR 0006](adr/0006-rootless-docker.md): the decision and its consequences.
- [Networking](networking.md): the networks and the k3s path.
