# A k3s node that does not run as your user. compose.yaml builds it.
# Docs: ../docs/networking.md#the-test-cluster
FROM rancher/k3s:v1.37.4-k3s1@sha256:df13d70f3ae9f8b4fc60516ef6c78d6f7da7367e41016611ed9a7f2e9b804f9a AS k3s

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
# rootlesskit runs k3s as uid 1000. k3s uses iptables for the Services.
RUN apk add --no-cache iptables rootlesskit shadow-subids slirp4netns su-exec
RUN adduser -D -u 1000 rootless
# The uids of the pods. They must not overlap uid 1000.
RUN echo rootless:100000:65536 | tee /etc/subuid >/etc/subgid
# A new volume gets the owner of its folder here.
RUN mkdir -p /var/lib/rancher/etc /var/lib/rancher/k3s/agent/containerd /var/lib/rancher/k3s/server/tls \
    && chown -R rootless /var/lib /var/log
# The settings that k3s writes stay in the volume of the node.
RUN ln -s /var/lib/rancher/etc /etc/rancher
COPY --from=k3s /bin /k3s/bin
ENV PATH=$PATH:/k3s/bin
COPY node.sh /
ENTRYPOINT ["/node.sh"]
