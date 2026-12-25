# A SPIFFE ID for the Compose sandbox, with the key out of the agent container

Question: The msb microVM is gone (#349). The sandbox is now the Docker Compose project `sandbox` on `runc`, with iron-proxy as the only way out. How can the sandbox get a SPIFFE ID for mTLS to an agentgateway that checks `source.spiffeId`, so that the private key never enters the agent container? Can iron-proxy hold the SVID? If not, which small upstream tool can? How does the SPIRE `docker` attestor find the container of a caller when the Workload API socket comes from a host agent?

Source: read on 2026-12-12. Local repo state: `main` at `6f994b5`. SPIRE releases (GitHub API), `CHANGELOG.md`, `doc/spire_agent.md`, `doc/plugin_agent_workloadattestor_docker.md` and `doc/plugin_agent_workloadattestor_unix.md` at `v1.16.0`, the docker attestor doc at `v1.15.5` (for a diff), and the Go source at `v1.16.0`: `pkg/agent/plugin/workloadattestor/docker/docker.go` and `docker_posix.go`, `pkg/common/containerinfo/extract.go`, `pkg/common/peertracker/uds_linux.go` and `tracker_linux.go`, `pkg/common/peertracker/listener_posix.go`. Linux `v6.12`: `net/core/sock.c`, `kernel/pid.c`, `fs/proc/base.c`, `Documentation/admin-guide/cgroup-v2.rst`. iron-proxy at `v0.61.0` (the pin of `.devcontainer/compose.yaml`) and `v0.64.0` (latest, 2026-12-10): `internal/config/config.go`, `internal/config/upstream_proxy.go`, `internal/proxy/proxy.go`, `internal/proxy/tunnel.go`, `internal/transform/transform.go`, and a GitHub issue search. ghostunnel `v1.12.0` (2026-12-09): `README.md`, `docs/certificates/spiffe-workload-api.md`, `docs/reference/manpage-linux.md`, release notes. spiffe-helper `v0.12.4` (2026-11-23): `README.md`. agentgateway `v1.8.1` (2026-12-01): release notes of v1.6.0 to v1.8.1, `crates/agentgateway/src/control/spiffe.rs`, `crates/agentgateway/src/transport/tls.rs`, `crates/agentgateway/src/cel/types.rs`, `controller/pkg/agentgateway/translator/testdata/gateways/tls-spiffe.yaml`. Docker Compose `v5.8.1`: `pkg/api/labels.go`. `docker/docs` `main`: `content/manuals/engine/install/linux-postinstall.md`. `spiffe/spire-tutorials` `main` at `c345f877`: `docker-compose/nested-spire/`. Repo files: `.devcontainer/compose.yaml`, `.devcontainer/policy/agent.yaml`, `.devcontainer/README.md`, `.devcontainer/agent/Dockerfile`, `code/agent-workload-identity/`.
Related: [microvm-workload-attestation-spire](microvm-workload-attestation-spire.md): that note read SPIRE `v1.15.5`. This note reads `v1.16.0`. The Broker API is still experimental, and no VM attestor came.
Related: [podman-sandbox-runtimes](podman-sandbox-runtimes.md): its spike D1 tested the SPIRE 1.16.0 `docker` attestor on rootful Docker with gVisor. This note uses that result for `runc`, and puts the SVID in a helper container, not in the sandbox.
Related: [agentgateway-spiffe-authz](agentgateway-spiffe-authz.md): that note read v1.5.0. This note reads the v1.8.1 source.
Related: [mcp-client-workload-identity](mcp-client-workload-identity.md): the two-identity design (SVID plus user JWT). This note says where the SVID key can live in the Compose sandbox.
Related: [spire-x509pop-attestation-messages](spire-x509pop-attestation-messages.md): the node step before the host agent. The message format, the open `AttestAgent` RPC, the CLI JSON names, and the `agent_path_template` for a stable agent ID.
Related: [rootless-runtime-for-sandbox](rootless-runtime-for-sandbox.md): a move to rootless Docker would make the label-forging risk real for this repo (2026-12-19).
Related: [nono-native-devcontainer](nono-native-devcontainer.md): nono 0.84.0 supports only JWT-SVIDs. X.509-SVID mTLS is "planned", so nono cannot hold the SVID for agentgateway either.

Evidence tags: **[spire-doc]** is a doc in `spiffe/spire` at `v1.16.0`. **[spire-src]** is Go source in `spiffe/spire` at `v1.16.0`. **[spire-rel]** is the SPIRE release list or the `v1.16.0` changelog. **[kernel]** is Linux source or docs at `v6.12`. **[ip-src]** is iron-proxy source at `v0.64.0`, also checked at `v0.61.0` where the claim says so. **[ip-issue]** is an iron-proxy GitHub issue. **[gu-doc]** is a ghostunnel doc or release note at `v1.12.0`. **[sh-doc]** is the spiffe-helper README at `v0.12.4`. **[ag-src]** is agentgateway source at `v1.8.1`. **[ag-rel]** is an agentgateway release note. **[compose-src]** is Docker Compose source at `v5.8.1`. **[docker-doc]** is the Docker docs source. **[tutorial]** is `spiffe/spire-tutorials`. **[repo]** is a file in this repo. **[note]** is another note in this folder. **[inference]** is my own conclusion.

## Verdict

1. The latest SPIRE release is `v1.16.0` (2026-11-05). The Broker API is still experimental. No new workload attestor came after 1.15.5. The six attestors are still `docker`, `k8s`, `slurm`, `systemd`, `unix` and `windows`. [spire-rel] [spire-doc]
2. The `docker` attestor fits the Compose sandbox. A host SPIRE agent reads the host PID of the caller from `SO_PEERCRED`, then the container ID from `/proc/<pid>/cgroup`, then the labels from the Docker API. This works through a bind-mounted socket with no `pid: host`. [spire-src] [kernel] [inference]
3. iron-proxy cannot hold the SVID. At `v0.61.0` and `v0.64.0` its upstream TLS config sets only `MinVersion`. It has no client certificate, no per-host certificate and no Workload API client. [ip-src]
4. The smallest upstream holder is ghostunnel `v1.12.0` in client mode with `--use-workload-api-addr`. It gets and rotates the SVID in memory and writes no key file. It is an L4 TLS tunnel, so it adds no L7 hop. [gu-doc] [inference]
5. spiffe-helper `v0.12.4` writes the key to a file and signals a process. It fits only a process that reads certificate files. iron-proxy does not read them. [sh-doc] [ip-src]
6. agentgateway `v1.8.1` still gives CEL the client ID as `source.spiffeId`. A listener with the SPIFFE certificate source always requires a client SVID from the local trust domain. It does not accept federated trust domains. [ag-src]
7. Recommendation: put the SVID in a new helper container that runs ghostunnel. Do not put it in iron-proxy (not possible) or in a host delegate (custom code, and the host is not reachable from the sandbox). [inference]

## 1. SPIRE release and APIs

| Claim | Source |
|---|---|
| The newest releases are `v1.16.0` (2026-11-05), then `v1.15.5` and `v1.14.9` (both 2026-10-20). No release came after 2026-11-05. | [spire-rel] GitHub API `releases` |
| The SPIFFE Broker API section says "Status: experimental", and "breaking changes may land before this configuration moves out of `experimental`". Its config is the `broker` block under `experimental`. | [spire-doc] `spire_agent.md`, "SPIFFE Broker API" |
| The Broker API has two reference types: `WorkloadPIDReference` and `KubernetesObjectReference`. Only the `k8s` attestor handles `KubernetesObjectReference`. | [spire-doc] `spire_agent.md` |
| 1.16.0 changes the Broker API: it "no longer serves JWT-SVIDs for admin or downstream entries" (#7259). | [spire-rel] `CHANGELOG.md` |
| The `doc/` folder lists the same six workload attestor docs at `v1.15.5` and at `v1.16.0`. | [spire-doc] GitHub API `contents/doc` at both tags |
| 1.16.0 removed "the mountinfo fallback from the container locator used by the `docker` and `k8s` workload attestors, as it could be forged" (#7288). | [spire-rel] `CHANGELOG.md` |
| 1.16.0 makes rootless Podman attestation opt-in with `use_rootless_podman` (#7293). It marks this as a possible breaking change. | [spire-rel] `CHANGELOG.md` |
| 1.16.0: "Agent SPIFFE IDs must now reside under `/spire/agent`". Other IDs fail, unless you set the experimental `allow_nonconforming_agent_ids` (#7314). | [spire-rel] `CHANGELOG.md` |
| The Delegated Identity API did not change. A delegate sends selectors or a PID on the admin socket. It "may impersonate" all workloads that it gets SVIDs for. | [spire-doc] `spire_agent.md`, "Delegated Identity API" |

## 2. The SPIRE `docker` workload attestor at v1.16.0

### Selectors and config

| Claim | Source |
|---|---|
| Selectors: `docker:label:<key>:<value>` for each label, `docker:env:<VAR>=<val>` for each environment variable, `docker:image_id:<Config.Image>`, and `docker:image_config_digest:<image ID>`. | [spire-doc] [spire-src] `docker.go`, `getSelectorValuesFromConfig` and `Attest` |
| With a `sigstore` block, the attestor also checks image signatures and adds `docker:image-signature:verified` and related selectors. | [spire-doc] |
| `image_id` is the image string of the container config, for example `envoyproxy/envoy:contrib-v1.29.1`. The doc says to use `REPOSITORY:TAG`, not the IMAGE ID column. | [spire-doc] [spire-src] |
| `image_config_digest` is "content-addressed, registry-agnostic". The code takes it from `ImageInspect(...).ID`. | [spire-doc] [spire-src] |
| Config keys (Unix): `docker_socket_path` (default `unix:///var/run/docker.sock`), `docker_version`, `container_id_cgroup_matchers`, `use_new_container_locator` (default `true`), `verbose_container_locator_logs`, `podman_socket_path`, `podman_socket_path_template`, `use_rootless_podman`, `sigstore`. | [spire-doc] [spire-src] `docker_posix.go`, `OSConfig` |
| The doc says the new container locator "has support for cgroups v2". The code turns it on when the key is unset. A stale code comment still says "defaults to false". | [spire-doc] [spire-src] `createHelper` |
| `container_id_cgroup_matchers` and the new locator cannot be used together. The matchers need `use_new_container_locator = false`, and the agent logs that the feature "will be removed in a future release". | [spire-src] `createHelper` |
| The `docker` attestor does not implement `AttestReference`, so it serves the Broker API only through a PID reference. | [spire-src] `docker.go` |
| A `unix` attestor with `discover_workload_path = true` must read `/proc/<pid>/exe`, "likely requiring the agent to either run as root or the same user as the workload". | [spire-doc] `plugin_agent_workloadattestor_unix.md` |

### How the agent finds the container of a caller

| Claim | Source |
|---|---|
| The agent reads the caller PID, UID and GID with `getsockopt(SO_PEERCRED)` on the accepted socket. | [spire-src] `peertracker/uds_linux.go` |
| The kernel fills the PID with `pid_vnr(sk_peer_pid)`. That is the PID number in the PID namespace of the process that calls `getsockopt`. If the peer is not visible in that namespace, the number is 0. | [kernel] `net/core/sock.c` `cred_to_ucred`, `kernel/pid.c` `pid_nr_ns` |
| The agent refuses PID 0: "could not resolve caller information". It opens `/proc/<pid>` and keeps the start time from `/proc/<pid>/stat`. Later it checks that the PID, the start time, the UID and the GID did not change. | [spire-src] `tracker_linux.go` |
| `/proc/<pid>/stat` and `/proc/<pid>/cgroup` have mode `S_IRUGO` (readable by all users). `/proc/<pid>/exe` is a link with stricter access. | [kernel] `fs/proc/base.c` |
| The locator reads only `/proc/<pid>/cgroup`. The code says the kernel controls this file, so it is "authoritative ... against an unprivileged workload", but "a process with root on the node can change cgroup membership". | [spire-src] `containerinfo/extract.go` |
| The locator walks the cgroup path back to the first 64-hex segment (`\b([[:xdigit:]]{64})\b`). A segment such as `docker-<id>.scope` matches. Two different IDs in one cgroup list cause an error. | [spire-src] `containerinfo/extract.go` |
| A reader in the initial cgroup namespace sees the full cgroup path of any process. A reader in another cgroup namespace sees a path relative to its own root, which can start with `/..`. | [kernel] `cgroup-v2.rst`, "Namespace" |
| Rootful Docker on cgroup v2 put a container in `/system.slice/docker-<ID>.scope`. SPIRE 1.16.0 attested it with default settings. | [note] [podman-sandbox-runtimes](podman-sandbox-runtimes.md), spike D1 |
| The SPIRE Workload API socket gets mode `0777` (`os.ModePerm`). The folder and the mounts control who can connect. | [spire-src] `peertracker/listener_posix.go` |

From these facts [inference]:

- A SPIRE agent that runs on the host is in the initial PID and cgroup namespaces. A process in a container connects through a bind-mounted socket. The agent then gets the host PID, and reads the full path `/system.slice/docker-<ID>.scope`. The container needs no `pid: host`.
- A SPIRE agent in a container without `pid: host` gets PID 0 for a peer in another container, and refuses it. The official Compose tutorial uses `pid: "host"` for this reason (see section 5).
- The agent needs no root for the locator or the peer tracker. It needs the Docker API for the labels.

### Non-root agent, rootful and rootless Docker, and who can forge a label

| Claim | Source |
|---|---|
| "The `docker` group grants root-level privileges to the user." | [docker-doc] `linux-postinstall.md` |
| About rootless Podman, the SPIRE doc says: the socket "lives in the workload owner's own runtime directory". So the workload "can present arbitrary container labels for its own UID". The doc says to pair those selectors with `unix:uid` or `unix:user`. | [spire-doc] "Podman support" |
| The doc has no text on rootless Docker. The code uses `docker_socket_path` for every container that is not Podman. | [spire-doc] [spire-src] `detectPodmanSocket` |
| A container that sets the labels of another workload gets that SVID. Anyone with Docker API access can do this. | [note] [podman-sandbox-runtimes](podman-sandbox-runtimes.md), spike D1 |
| Spike D1 ran the SPIRE agent as a non-root host user. It said to use only the `project` and `service` Compose labels in entries, because other labels hold the host config path. | [note] [podman-sandbox-runtimes](podman-sandbox-runtimes.md), spike D1 |
| Compose sets `com.docker.compose.project`, `com.docker.compose.service`, and `com.docker.compose.oneoff` (`True` for a container of `compose run`). It also sets `com.docker.compose.image` (the image digest) and `com.docker.compose.project.working_dir`. | [compose-src] `pkg/api/labels.go` |
| The host runs rootful Docker Engine. The agent image makes the user `agent` with uid 1000. | [repo] `.devcontainer/compose.yaml` line 1, `.devcontainer/README.md`, `.devcontainer/agent/Dockerfile` |

From these facts [inference]:

- On rootful Docker, only root and the `docker` group can set labels. A container process cannot move to another cgroup, because the Docker scope belongs to root and the container has no capabilities. So the label selectors are as strong as root on the host.
- On rootless Docker, the daemon socket and the cgroups belong to the user. A process of that uid could forge labels or the cgroup path. Spike D found the same weak points for rootless Podman. This repo uses rootful Docker, so this does not apply.
- `image_id` does not pin content when the image string is a tag. `image_config_digest` pins the content. Each image update then needs a new entry.
- A non-root agent in the `docker` group works, but it is root-equivalent through the socket. Use a dedicated system user, not uid 1000. Container processes of the `agent` user also run as host uid 1000, because the host has no user namespace remap.

## 3. Who can present the SVID to the gateway

### iron-proxy

| Claim | Source |
|---|---|
| The GitHub repo `ironsh/iron-proxy` now redirects to `paradigmxyz/iron-proxy`. The image name in `compose.yaml` is still `docker.io/ironsh/iron-proxy`. | [ip-src] GitHub API redirect. [repo] `.devcontainer/compose.yaml` |
| The upstream HTTP transport uses `TLSClientConfig: &tls.Config{MinVersion: tls.VersionTLS12}`. The WebSocket dial uses the same config. There is no `Certificates`, no `GetClientCertificate` and no custom `RootCAs`. This is the same at `v0.61.0`. | [ip-src] `internal/proxy/proxy.go`, `buildTransport` and the WebSocket dial |
| The top-level config has no upstream certificate key. The `tls` block holds only the MITM CA, the cache size, the leaf expiry and the mode. | [ip-src] `internal/config/config.go` |
| `ClientCert` in `TransformContext` is a field about the inbound connection. No code uses it for an upstream dial. | [ip-src] `internal/transform/transform.go` |
| `tls.mode` is `mitm` or `sni-only` for the whole proxy. No per-host passthrough exists. So a client certificate from a client behind iron-proxy cannot reach the gateway. | [ip-src] `config.go`, `tunnel.go` |
| The tunnel listener accepts CONNECT, SOCKS5, and absolute-form plain HTTP requests. | [ip-src] `internal/proxy/tunnel.go`, `handleTunnel` |
| `proxy.upstream_proxy` sends all outbound traffic of iron-proxy through one upstream proxy, with `NO_PROXY` exceptions. It is not a per-host TLS option. | [ip-src] `internal/config/upstream_proxy.go` |
| An issue search for mTLS, client certificate or SPIFFE found one related issue. Issue #294 (open) asks for "an mTLS reverse listener for clients that cannot trust the MITM CA". It is about inbound mTLS, not upstream. | [ip-issue] |

### ghostunnel

| Claim | Source |
|---|---|
| Latest release `v1.12.0` (2026-12-09). Images: `ghostunnel/ghostunnel:v1.x.x-alpine`, `-debian` and `-distroless` on Docker Hub. | [gu-doc] GitHub API, `README.md` |
| Client mode: "plain TCP/UNIX listener -> TLS target". Flags: `--listen`, `--target`, `--unsafe-listen` (listen on an address that is not localhost), `--override-server-name`, `--proxy`, `--verify-cn`, `--verify-ou`, `--verify-dns`, `--verify-uri`. | [gu-doc] `manpage-linux.md` |
| `--use-workload-api-addr=ADDR` (or `SPIFFE_ENDPOINT_SOCKET`) turns on the Workload API. `--use-workload-api-timeout` (default `10m`) limits the wait for the first certificate. | [gu-doc] `spiffe-workload-api.md`, `manpage-linux.md` |
| With the Workload API, ghostunnel "automatically watches for updates" of the SVID and the bundle, with no restart. | [gu-doc] `spiffe-workload-api.md` |
| In client mode, SPIFFE authentication replaces hostname checks. "Use `--verify-uri` to pin the expected SPIFFE ID" of the server. | [gu-doc] `spiffe-workload-api.md` |
| Example: `ghostunnel client --use-workload-api --listen localhost:8080 --target localhost:8443 --verify-uri spiffe://domain.test/backend`. | [gu-doc] `spiffe-workload-api.md` |
| Landlock is on by default, in best-effort mode. | [gu-doc] `README.md`, "Landlock Support" |
| v1.12.0 adds client mode through an HTTPS CONNECT proxy with its own client certificate (`--proxy-keystore`, `--proxy-cert`, `--proxy-key`). | [gu-doc] release notes |

### spiffe-helper

| Claim | Source |
|---|---|
| Latest release `v0.12.4` (2026-11-23). | [sh-doc] GitHub API |
| It gets the X.509 SVID from the Workload API, writes it to files, and signals or starts a process at each renewal. | [sh-doc] |
| Config (HCL): `agent_address`, `cert_dir`, `svid_file_name`, `svid_key_file_name`, `svid_bundle_file_name`, `key_file_mode` (example `0600`), `daemon_mode`, `cmd`, `cmd_args`, `pid_file_name`, `renew_signal`, `include_federated_domains`, `hint`, and `health_checks.*`. | [sh-doc] |
| The README recommends daemon mode with a file watcher. Files are "replaced atomically". | [sh-doc] |

From these facts [inference]:

- iron-proxy cannot use spiffe-helper files, because it has no setting for an upstream certificate. A spiffe-helper path needs a second TLS client anyway. That client is then the holder, and the key is also on disk.
- ghostunnel is the shortest upstream path. It needs no custom code, keeps the key in memory, and is L4. The owner prefers one L7 hop and upstream parts. ghostunnel meets both.

## 4. agentgateway changes after v1.5.0

| Claim | Source |
|---|---|
| Latest release `v1.8.1` (2026-12-01). The release notes of v1.6.0 to v1.8.1 have no SPIFFE change. v1.8.0 adds backend mTLS certificates "loaded and hot-reloaded from files" (`mtlsCertificateRef`). | [ag-rel] |
| `TlsInfo.spiffe_id` is "the first `spiffe://` URI SAN of the downstream client certificate". agentgateway sets it for any SPIFFE ID, not only the Istio shape. | [ag-src] `transport/tls.rs` |
| The SPIFFE server config: "Incoming connections must present a client SVID that chains to the gateway's own trust domain bundle (mutual TLS is always required). Only the local trust domain is accepted. SPIFFE federation across trust domains is not supported. Use the `source.spiffeId` CEL field for applying further restrictions." | [ag-src] `control/spiffe.rs`, `server_config` |
| The SPIFFE listener turns off TLS session resumption, so a peer cannot keep a session after its SVID expires. | [ag-src] `control/spiffe.rs`, `build_server_config` |
| A Gateway listener with `tls.options` `agentgateway.dev/tls-certificate-source: SPIFFE` becomes `certificateSource: SPIFFE`. This is the same option as in v1.5.0. | [ag-src] `tls-spiffe.yaml` test data |

## 5. Official SPIRE pattern for Docker Compose

| Claim | Source |
|---|---|
| `spire-tutorials` has three Compose examples: `federation`, `metrics` and `nested-spire`. The last commit is from 2025-04-23. | [tutorial] GitHub API |
| `nested-spire` runs the SPIRE agent in a container with `pid: "host"` and a mount of `/var/run/`. The attested containers also have `pid: "host"` and a label `org.example.name`. The agent uses `WorkloadAttestor "docker"` with empty `plugin_data`. The images are SPIRE `1.11.2`. | [tutorial] `docker-compose/nested-spire/docker-compose.yaml`, `root/agent/agent.conf` |

The tutorial is old and gives the agent container the Docker socket. A host agent needs neither. [inference]

## For this repo

All items in this section are [inference] unless they have another tag.

1. **SPIRE agent on the host.** Run SPIRE `v1.16.0` as a system service, as a dedicated user in the `docker` group. It attests the node with `x509pop`, as in [ADR 0002](../../code/agent-workload-identity/docs/adr/0002-the-host-registers-its-entries-under-its-own-names.md). Use `WorkloadAttestor "docker"` with default settings, and `unix` without `discover_workload_path`.
2. **Helper container.** Add a Compose service, for example `mtls`, with the ghostunnel image pinned by digest. Use the hardening of the proxy service: its own uid, `read_only`, `cap_drop: [ALL]` and `no-new-privileges`. Bind-mount only the folder of the Workload API socket, read-only. The BuildKit mount shows that a socket in a read-only folder mount still works. [repo] `.devcontainer/compose.yaml`
3. **Entry.** Selectors: `docker:label:com.docker.compose.project:sandbox`, `docker:label:com.docker.compose.service:mtls`, `docker:label:com.docker.compose.oneoff:False` and `unix:uid:<helper uid>`. Add `docker:image_config_digest:<digest>` to pin the image, but then each image update needs a new entry.
4. **Command.** `ghostunnel client --use-workload-api-addr unix:///run/spire/api.sock --listen <helper IP>:<port> --unsafe-listen --target <gateway>:443 --verify-uri <gateway SPIFFE ID>`. The helper needs a route to the gateway, so it also joins the `default` network, as the proxy does.
5. **Never mount the socket into `agent` or `proxy`.** The socket has mode `0777`. A process that can reach it gets the SVID of its container. A process in `agent` must not get any SVID. [spire-src]
6. **Open choice: the path from the agent to the helper.**
   - (a) Direct. The MCP client connects with plain HTTP to the helper, with the helper IP in `NO_PROXY`. agentgateway is the only L7 hop. iron-proxy does not log this traffic, and it cannot swap a placeholder for the user JWT.
   - (b) Through iron-proxy. The MCP client sends plain HTTP through `HTTP_PROXY`. iron-proxy logs it, can swap a JWT placeholder, and sends it to the helper. This needs a policy change: `upstream_deny_cidrs` denies `10.0.0.0/8` today. Put the helper on a separate internal network with the proxy only, so the agent cannot skip iron-proxy. [repo] `.devcontainer/policy/agent.yaml`
   - Choose (b) if the user JWT must stay out of the agent container. That is the design of [mcp-client-workload-identity](mcp-client-workload-identity.md). Otherwise (a) is simpler.
7. **What the identity proves.** The SVID proves "this Compose service on this host". Any process in the agent container that reaches the helper can use the identity, but it cannot copy the key. This matches the threat model of iron-proxy for API tokens. [note] [agent-sandbox-single-container](agent-sandbox-single-container.md)
8. **The old code.** The `msbvm` plugin and the delegate in `code/agent-workload-identity/` depend on msb. This design does not need them. The node entry and the trust domain stay. The gateway needs `source.spiffeId` rules for the new ID, and the same trust domain, because agentgateway does not accept federation. [repo] [ag-src]

## Gaps

- No live test. Spike D1 tested the `docker` attestor on rootful Docker with gVisor, not with `runc`. With `runc`, a non-root process in the helper is the real peer. I expect `unix:uid` to match it, but I did not test it.
- I did not test ghostunnel with a read-only root, no capabilities and Landlock in a container. I did not check its image digest or signature.
- I did not check that the cgroup path on this host is `/system.slice/docker-<ID>.scope` today. The Docker cgroup driver sets it. Check it with `cat /proc/<pid>/cgroup` from the host.
- I did not read whether a systemd user unit (as opposed to a system unit) keeps the agent alive after logout.
- I did not check that the SPIRE server of part 3 accepts a 1.16.0 agent, or that its agent IDs are under `/spire/agent`.
- The sandbox proxy blocked `man7.org`. I read the kernel source for the `SO_PEERCRED` and `/proc` facts.
- The image of iron-proxy is still `docker.io/ironsh/iron-proxy`. I did not check that new releases publish to that name after the repo move.
