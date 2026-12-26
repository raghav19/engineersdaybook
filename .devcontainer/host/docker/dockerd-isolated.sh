#!/bin/sh
# Starts the rootless dockerd with less access to the host. Docs: ../../docs/host-setup.md#the-isolated-daemon
# dockerd-rootless.sh runs it through DOCKERD (../systemd/user/docker.service.d/rootless.conf).
set -eu

# A privileged container gets each device in /dev, and root in it is your user.
# Keep only the devices that containers need.
dev=/run/isolated-dev
mkdir -p "$dev"
mount -t tmpfs -o mode=0755 tmpfs "$dev"
mkdir "$dev/net" "$dev/pts" "$dev/shm"
for name in null zero full random urandom tty kmsg fuse net/tun; do
    touch "$dev/$name"
    mount --bind "/dev/$name" "$dev/$name"
done
mount --rbind /dev/pts "$dev/pts"
mount -t tmpfs -o mode=1777 tmpfs "$dev/shm"
ln -s pts/ptmx "$dev/ptmx"
ln -s /proc/self/fd "$dev/fd"
mount --rbind "$dev" /dev

# Containers reach the Internet, but not this machine or the local network.
netns() { nsenter -n"$ROOTLESSKIT_STATE_DIR/netns" "$@"; }
uplink=$(netns ip -4 route show default | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)
netns iptables -N DOCKER-USER
for range in 10.0.0.0/8 100.64.0.0/10 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16; do
    netns iptables -A DOCKER-USER -o "$uplink" -d "$range" -j REJECT
done
netns ip6tables -N DOCKER-USER
netns ip6tables -A DOCKER-USER -o "$uplink" -j REJECT

# `just cluster-up` checks this label.
exec dockerd --label sandbox.isolated=true "$@"
