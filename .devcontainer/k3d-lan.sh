#!/bin/sh
# Runs in each k3d node at its start: pods cannot reach your machine or the local network. See k3d.yaml.
# The services of the cluster have private addresses too, so they keep a route.
ip route add 10.43.0.0/16 dev eth0
for range in 10.0.0.0/8 100.64.0.0/10 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16; do
    ip route add unreachable "$range"
done
