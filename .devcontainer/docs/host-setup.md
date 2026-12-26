# Host setup for rootless Docker

> You can do steps 1 to 5 now: rootful Docker stays the default. Do steps 6 to 9 after #832 and #797 merge.

Do these steps one time, on the host, in your main checkout. The host is Arch Linux (Omarchy) with a systemd user manager. The reasons for the move are in [ADR 0006](adr/0006-rootless-docker.md) and [ADR 0009](adr/0009-rootless-docker-again.md).

## The idea

- The Docker daemon runs as your user, not as root. A container escape lands on a subuid that owns no host file.
- A subuid range that starts at 100000 gives each container uid a fixed host uid. A host file can then hold a plain number.
- The proxy reaches the k3s API on the host loopback, at `172.16.0.2`.
- Each host setting is a file in `.devcontainer/host/`. You link two files into `~/.config`.

## The cast

On the host, owned by root:

- `/etc/systemd/system/user@.service.d/delegate.conf`: optional. Gives the cgroup controllers to your user manager if systemd does not.
- `/etc/subuid` and `/etc/subgid`: hold a range for your user that starts at 100000.

On the host, owned by your user:

- `~/.local/bin/dockerd-rootless.sh`: the start script of Docker.
- `~/.config/systemd/user/docker.service`: the user unit. It runs the script, opens the host loopback and sets the RootlessKit network `172.16.0.0/24`.
- `~/.config/docker/daemon.json`: the config of the rootless daemon. It sets `host-gateway-ip`.
- The Docker context `rootless`: points the `docker` CLI to the socket of your daemon.

### `daemon.json`

JSON has no comments, so this section explains the file.

- `host-gateway-ip` is the address of the name `host-gateway` in a container.
- `compose.yaml` points the name `kubernetes` of the proxy to `host-gateway`.
- `172.16.0.2` is the host loopback in the network of `docker.service`. k3s listens there on port 6443.
- The value must match `--cidr=172.16.0.0/24` in `docker.service`. With `slirp4netns` and `pasta`, the host loopback is at the address `.2` of that network.

## Steps

Do the steps in this order. Each step has a command and a check. Rootful Docker stays until step 9, so you can go back.

### 1. Check the host

```shell
sysctl kernel.unprivileged_userns_clone
stat -fc %T /sys/fs/cgroup
cat /sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers
loginctl show-user "$USER" --property=Linger
```

Check:

- The first command prints `kernel.unprivileged_userns_clone = 1`.
- The second command prints `cgroup2fs`, which is cgroup v2.
- The third command prints `cpu`, `cpuset`, `io`, `memory` and `pids`. If one is missing, do [Add the cgroup controllers](#add-the-cgroup-controllers).
- The last command prints `Linger=yes`. If not, run `sudo loginctl enable-linger "$USER"`. With linger, the daemon starts at boot and stays after you log out.

### 2. Install the packages

```shell
sudo pacman -S --needed docker docker-compose docker-buildx rootlesskit passt
mkdir -p ~/.local/bin
curl -fsSLo ~/.local/bin/dockerd-rootless.sh https://raw.githubusercontent.com/moby/moby/docker-v29.10.1/contrib/dockerd-rootless.sh
echo "200203633806081a401e60aefdf68a8fa73fc7dc80aa854c52a69d47710a3488  $HOME/.local/bin/dockerd-rootless.sh" | sha256sum -c && chmod 0755 ~/.local/bin/dockerd-rootless.sh
```

- `dockerd-rootless.sh` is the start script of Docker. The Arch package `docker` does not hold it. The AUR package `docker-rootless-extras` is another way to get it.
- The [Docker guide](https://docs.docker.com/engine/security/rootless/) uses `dockerd-rootless-setuptool.sh install`. Do not run it here. It writes its own `docker.service` and selects the context `rootless` at once. Steps 4, 5 and 7 do the same work, with the unit in git and the volume copy before the switch.
- `passt` has the network driver `pasta`. Docker selects the driver: `slirp4netns` if you have it, else `pasta`. The tests used `pasta`.

Check: `sha256sum` prints `OK`. After a new major version of the package `docker`, get the script of that version again.

### 3. Check the subuid range

```shell
getsubids "$USER"
getsubids -g "$USER"
```

Check: each line starts with `0: <user> 100000`, and the count is 65536 or more. Container uid 1000 of the agent is then host uid `100999`. The BuildKit drop-in uses this mapping.

If you have no range, add one:

```shell
sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$USER"
```

If your range starts at another number, change it. Trap: rootless Podman keeps its files with the uids of the old range. Run `podman system reset` first if you do not need them.

### 4. Link the user files

Run this in your main checkout:

```shell
mkdir -p ~/.config/systemd/user ~/.config/docker
ln -s "$PWD/.devcontainer/host/systemd/user/docker.service" ~/.config/systemd/user/docker.service
ln -s "$PWD/.devcontainer/host/docker/daemon.json" ~/.config/docker/daemon.json
systemctl --user daemon-reload
```

If `ln` says that the file exists, compare the old file with the repo file. Then move the old file away.

Check: `systemctl --user cat docker.service` shows `ExecStart=%h/.local/bin/dockerd-rootless.sh`. The package `docker` has a system unit with the same name. `systemctl --user` uses the user unit.

After this step, git holds the user settings. The links follow the branch of your main checkout. To apply a change, run:

```shell
systemctl --user daemon-reload
systemctl --user restart docker.service
```

### 5. Start the daemon

```shell
systemctl --user enable --now docker.service
docker context create rootless --docker "host=unix://$XDG_RUNTIME_DIR/docker.sock"
docker --context rootless info
```

The context holds a literal path. The shell expands `$XDG_RUNTIME_DIR` before Docker reads it.

Check these lines of `docker info`:

- `Security Options:` shows `rootless`.
- `Cgroup Driver: systemd` and `Cgroup Version: 2`.
- `Storage Driver:` is not `vfs` and not `fuse-overlayfs`.
- No `WARNING` line about `cpu`, `cpuset`, `io`, `memory` or `pids`.

### 6. Copy the agent image and the home volume

The rootless daemon has its own store. Both daemons run now, so you copy from one to the other. The context `default` is rootful Docker.

Close your agent sessions, then stop the old sandbox. Do not use `-v`: it removes the volumes.

```shell
docker --context default compose -p sandbox down
```

Copy the agent image, then the volume `sandbox-home`:

```shell
img=$(yq '.services.agent.image' .devcontainer/compose.yaml)
docker --context default save "$img" | docker --context rootless load
docker --context rootless pull "$img"
docker --context default run --rm --network none --user 0 -v sandbox-home:/v:ro --entrypoint tar "$img" \
    -C /v --exclude=./.cache --numeric-owner -cf - . |
  docker --context rootless run --rm -i --network none --user 0 -v sandbox-home:/v --entrypoint tar "$img" \
    -C /v --numeric-owner -xpf -
```

The copy has no name. The `pull` finds the layers and only adds the name.

`tar` prints `socket ignored` for each socket. This is not an error. The old volume does not change.

Check: this command prints `agent`. Your clone, the logins and the Claude sessions belong to the agent.

```shell
docker --context rootless run --rm --user 0 -v sandbox-home:/v --entrypoint stat "$img" -c %U /v/.claude
```

`sandbox-cache` starts empty. The tools fill it again.

### 7. Select the daemon

```shell
docker context use rootless
docker context ls
```

Check: the list shows `rootless *`. `DOCKER_HOST` must not be set, because it replaces the context.

Each `docker`, `devcontainer` and `k3d` command now uses rootless Docker. Run `docker login ghcr.io` again only if a pull gets `unauthorized` or `denied`.

### 8. Start the sandbox

```shell
devcontainer up --workspace-folder .
```

Then do the checks in [Check the sandbox on rootless Docker](#check-the-sandbox-on-rootless-docker).

To go back, stop the sandbox, run `docker context use default`, and check out the commit before the switch.

The k3d clusters do not move. Create a cluster again:

```shell
k3d cluster create <name> --api-port 6443
```

Trap: a k3s image such as 1.35 stops with `open /dev/kmsg: operation not permitted`. Use `--image rancher/k3s:v1.37.1-k3s1`, or add `--k3s-arg '--kubelet-arg=feature-gates=KubeletInUserNamespace=true@server:*'`.

`--api-port 6443` is for the cluster that the agent reads. Without it, k3d uses a random port. Then restart the sandbox, so that the proxy reads the new CA.

### 9. Remove rootful Docker

Do this step only when the new sandbox works for some days. It removes your way back.

```shell
sudo systemctl disable --now docker.service docker.socket
sudo gpasswd -d "$USER" docker
```

The `docker` group gives root on the host, so you leave it. The next login applies this change.

Check: `systemctl is-enabled docker.service docker.socket` prints `disabled` two times. After the next login, `id -nG` does not show `docker`.

`/var/lib/docker` holds the old images and volumes. List them before you remove the folder.

### Add the cgroup controllers

Do this only if step 1 shows a missing controller. systemd 252 and later gives them by default.

```shell
sudo install -D -m 0644 \
  .devcontainer/host/systemd/system/user@.service.d/delegate.conf \
  /etc/systemd/system/user@.service.d/delegate.conf
sudo systemctl daemon-reload
```

Then reboot. With linger, a logout does not restart your user manager. The drop-in is a copy, not a link: a link to `/home` would let your user change a system unit.

## Check the sandbox on rootless Docker

These checks are the spikes S1 to S8 of [rootless-runtime-for-sandbox](../../docs/research/rootless-runtime-for-sandbox.md#open-questions-spike-on-the-host).

- Do the checks after step 8.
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

On the host, do the check of step 1 again.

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

Do these commands one time on rootful Docker before step 6, and write down the numbers. Then do them again on rootless Docker.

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
- **The fixed start of the range:** each host file holds a plain number ([ADR 0006](adr/0006-rootless-docker.md)).
- **`docker.service`:** the Docker docs enable the service. With linger, it starts at boot.
- **Two daemons during the move:** the copy needs no file in between, and you can go back.
- **Copy only `sandbox-home`:** the tools fill `sandbox-cache` again.

## The names

- **Rootful store:** `/var/lib/docker`, the data of the root daemon.
- **Rootless store:** `~/.local/share/docker`, the data of your daemon.
- **Host loopback:** the host `127.0.0.1`. In a rootless container it is at `172.16.0.2`.
- **Subuid range:** the host uids that your user can map into a container.

## Where each part is in the repo

- [`host/systemd/user/docker.service`](../host/systemd/user/docker.service): the user unit of rootless Docker.
- [`host/docker/daemon.json`](../host/docker/daemon.json): the daemon config.
- [`host/systemd/system/user@.service.d/delegate.conf`](../host/systemd/system/user@.service.d/delegate.conf): the cgroup delegation.

## What comes next

- [ADR 0006](adr/0006-rootless-docker.md): the decision and its consequences.
- [Networking](networking.md): the networks and the k3s path.
