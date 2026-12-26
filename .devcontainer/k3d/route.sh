#!/bin/sh
# k3s needs a default route to start. This one leads nowhere: the network is closed.
ip route add default dev eth0
