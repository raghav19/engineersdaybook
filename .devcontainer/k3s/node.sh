#!/bin/sh
# Starts a node of compose.yaml. It does only what Compose cannot declare.
# Docs: ../docs/networking.md#the-test-cluster
set -eu

if [ "${1:-}" != in-rootlesskit ]; then
    # Part 1, as root of the container. Root only prepares the node.
    # Docker refuses writable cgroups in rootless mode, so the node makes them writable.
    mount -o remount,bind,rw none /sys/fs/cgroup
    chown rootless /sys/fs/cgroup /sys/fs/cgroup/cgroup.*

    # Blocks your machine, the local network and the other containers. The Internet stays open.
    # The cluster cannot change these rules: they are outside its network namespace.
    iptables -A OUTPUT -d "$NODES" -j ACCEPT
    iptables -A OUTPUT ! -o lo -d 10.0.0.0/8,100.64.0.0/10,169.254.0.0/16,172.16.0.0/12,192.168.0.0/16 \
        -m conntrack ! --ctstate ESTABLISHED,RELATED -j REJECT

    # Trap: the kubelet sees all memory of the host. This limit makes it respect mem_limit.
    total=$(awk '/MemTotal/ { print int($2 / 1024) }' /proc/meminfo)
    limit=$(($(cat /sys/fs/cgroup/memory.max) / 1048576))
    export EVICT="memory.available<$((total - limit + 100))Mi,nodefs.available<5%,imagefs.available<5%"

    # The options from `command` in compose.yaml. List: https://github.com/rootless-containers/rootlesskit
    export OPTIONS="$*"
    # shellcheck disable=SC2016 # The inner shell expands $OPTIONS.
    exec su rootless -s /bin/sh -c 'exec rootlesskit --net=slirp4netns --disable-host-loopback --port-driver=builtin \
        --copy-up=/etc --copy-up=/run --pidns --cgroupns --utsns --ipcns --evacuate-cgroup2=init \
        $OPTIONS /node.sh in-rootlesskit'
fi

# Part 2, as uid 1000, which owns no host file.
# Trap: on rootful Docker, uid 1000 can be your user.
# Without the file `keep`, the node starts empty. ../docs/networking.md#reset-the-cluster
data=/var/lib/rancher
[ -e $data/keep ] || find $data /tls -mindepth 1 -delete
touch $data/keep
mkdir -p $data/etc $data/k3s/server $data/k3s/agent
ln -s $data/etc /etc/rancher
ln -sfn /tls $data/k3s/server/tls
ln -sfn /images $data/k3s/agent/containerd
# The node exporter of Prometheus needs it.
mount --make-rshared /

# Keeps one version of each image: the one in use. ../docs/networking.md#the-image-cache
while sleep 300; do
    used=$(crictl ps -a -o json) || continue
    crictl images --no-trunc | awk -v used="$used" '
        NR > 1 { repo[NR] = $1; id[NR] = $3; if (index(used, $3)) busy[$1] = 1 }
        END { for (i in id) if (repo[i] in busy && !index(used, id[i])) print id[i] }
    ' | sort -u | xargs -r crictl rmi || true
done &

exec k3s "$ROLE" --kubelet-arg=eviction-hard="$EVICT"
