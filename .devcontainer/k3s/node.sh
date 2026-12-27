#!/bin/sh
# Starts a node of compose.yaml. It has only the steps that Compose cannot declare.
# Docs: ../docs/networking.md#the-test-cluster
set -eu

if [ "${1:-}" != in-rootlesskit ]; then
    # As root of the container: lets k3s set limits for pods.
    # Rootless Docker refuses its own option for it, `writable-cgroups`.
    mount -o remount,bind,rw none /sys/fs/cgroup
    chown rootless /sys/fs/cgroup /sys/fs/cgroup/cgroup.*
    # "$@" is `entrypoint` and `command` of compose.yaml.
    exec su-exec rootless rootlesskit "$@" /node.sh in-rootlesskit
fi

# As uid 1000. Lets pods see new mounts of the node, as on a normal Linux host.
mount --make-rshared /
exec k3s "$ROLE"
