# Guardrails for a k3d cluster that a cluster admin cannot change

Question: an AI agent is cluster admin of a local k3d cluster on rootless Docker. How do we stop its pods from getting into a node, the host and the local network, with rules that the agent cannot change?

Source: Research date 2026-12-26. The Kubernetes docs at `kubernetes/website` `main`, the feature list of Kubernetes `v1.37.4`, the k3d `v5.9.0` source, and tests with k3s `v1.37.4+k3s1` on rootless Docker 29.10.1. A tag shows the evidence: `[docs]`, `[src]` or `[measured]`.

Related: [k3s-in-a-rootless-container](k3s-in-a-rootless-container.md): replaces this answer for the sandbox. The boundary is the container, so addons that need the node work.

## Answer

Set the Pod Security level `baseline` as the default, and lock it with one admission policy. The API server reads both from disk. Then close the routes of the nodes. All of it fits in the config file of k3d and one script of 5 commands.

## The risk

- Root in a rootless container is the user of the host. A k3d node is privileged, so it gets each host device. A node opened `/dev/uinput`, the virtual keyboard. [measured]
- Rules in the cluster do not stop an admin. The docs say: "A user with sufficient privileges can delete or modify critical admission policies." [docs: [Manifest-Based Admission Control](https://kubernetes.io/docs/reference/access-authn-authz/manifest-admission-control/)]

## Rules from disk

- `staticManifestsDir` in `AdmissionConfiguration` loads admission policies from a folder. They are "not visible or changeable through the Kubernetes API". [docs, same page]
- The feature gate `ManifestBasedAdmissionControlConfig` is alpha in 1.36, and beta and on by default in 1.37. [src: [`kube_features.go` v1.37.4](https://github.com/kubernetes/kubernetes/blob/v1.37.4/staging/src/k8s.io/apiserver/pkg/features/kube_features.go)]
- Each name ends with `.static.k8s.io`. A policy cannot use `paramKind`. [docs, same page]
- k3s takes the file with `--kube-apiserver-arg=admission-control-config-file=<path>`. [measured]
- PodSecurityPolicy left Kubernetes in 1.25. Pod Security Admission replaces it. [docs: [Pod Security Policies](https://kubernetes.io/docs/concepts/security/pod-security-policy/)]
- The `PodSecurity` plugin takes a default level for all namespaces from the same file. A label on a namespace changes the level. [docs: [Enforce Pod Security Standards by Configuring the Built-in Admission Controller](https://kubernetes.io/docs/tasks/configure-pod-container/enforce-standards-admission-controller/)]
- A static policy on `namespaces` can refuse that label. It must also match `namespaces/*`: a patch of `namespaces/status` and a replace of `namespaces/finalize` set the label in our first version. [measured]
- `baseline` checks pods, not volumes, so the policy also refuses a `hostPath` or `local` PersistentVolume. [measured]
- As admin, each of these failed: [measured]
  - a privileged pod, init container or debug container
  - `hostPath`, `hostNetwork`, `hostPID` and `SYS_ADMIN`
  - a `hostPath` or `local` volume, and `kubectl debug node`
  - a delete or a replacement of the policy
  - a Pod Security label, and impersonation of `system:masters`
- CoreDNS, metrics-server and Traefik of k3s run with the rules. The k3s storage and load balancer need the node, so we turned them off. [measured for the three, inference for the two]

## The routes

- The entrypoint of k3d runs each `/bin/k3d-entrypoint-*.sh` before k3s. [src: [`k3d-entrypoint.sh` v5.9.0](https://github.com/k3d-io/k3d/blob/v5.9.0/pkg/types/fixes/assets/k3d-entrypoint.sh)]
- `ip route add unreachable <private range>` in the node stops its pods. The Internet, the other pods and the services still work. A pod without `NET_ADMIN` cannot change a route. [measured]
- The `files` list of k3d writes each file with mode 0644, so the entrypoint stops with `Permission denied`. A `volumes` entry keeps the executable bit. [measured]
- The port rules of nono do not help: they limit the process that nono starts, and a pod is not its child. [inference]

## What stays open

- A container runtime or kernel bug can still open a way from a pod to its node.
- A pod can send data to the Internet.
