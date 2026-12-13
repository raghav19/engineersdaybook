---
status: accepted
---

# The host runs its own SPIRE server

The sandbox identity starts with a proof of the node. A SPIRE server and a SPIRE agent run on the host as systemd system units. The agent proves the host to the server with `x509pop`. [`host/spec.yaml`](../../host/spec.yaml) says which agent record must exist. This ADR says how the owner sets up the parts.

## Decision

- The server and the agent run as the system units `spire-server.service` and `spire-agent.service` in `/etc/systemd/system/`. Each unit has its own system user: `spire-server` and `spire-agent`.
- The server listens on `127.0.0.1:8081` only. The trust domain is `mcp.local`.
- The SPIRE version is `v1.16.0`. The archive is `spire-1.16.0-linux-amd64-musl.tar.gz`. Its `_sha256sum.txt` file checks it.
- The node attestor is `x509pop` in the mode `external_pki`. The server reads the node CA certificate from `ca_bundle_path`.
- The server sets `agent_path_template = "/{{ .PluginName }}/cn/{{ .Subject.CommonName }}"`. So the agent ID is `spiffe://mcp.local/spire/agent/x509pop/cn/<host>`. No node entry exists.
- `<host>` is the output of `hostname -s` in lower case. Today it is `omarchy`.
- The node CA has an ECDSA P-256 key and is valid for 5 years. Its key stays in `/etc/spire/node-ca/node-ca.key`, owner `root`, mode `0600`.
- The node certificate has an ECDSA P-256 key and is valid for 1 year. It has the CN `<host>`, the key usage `digitalSignature` and the URI SAN `x509pop://mcp.local/github-id/raghav19`. Its key is `/etc/spire/agent/node.key`, owner `spire-agent`, mode `0600`.
- No private key goes into git.

## Considered options

- **The SPIRE server of part 3 in k3s.** It did not answer from the sandbox. The identity of the host would also need the cluster to run.
- **systemd user units.** A user unit can stop at logout, unless the owner sets `loginctl enable-linger`. A system unit starts at boot.
- **One system user `spire` for both units.** In step 2 the agent reads the Docker socket for the `docker` attestor. The server must not get that access.
- **The default agent ID with a node entry.** The default ID has the fingerprint of the node certificate. Each new certificate then adds an agent record, and the rule "this agent and no other" of the spec fails.
- **Delete the node CA key after setup.** A new node certificate would then need a new CA and a new `ca_bundle_path` on the server.

## Consequences

- This ADR replaces two parts of [ADR 0002](0002-the-host-registers-its-entries-under-its-own-names.md): the node entry, and `host-register` through `kubectl`. The rule "the node name is the host name in lower case" stays.
- The agent attests again at each renewal of its SVID. An expired node certificate stops the agent when its SVID expires. The owner makes a new node certificate before the 1 year ends.
- Root on the host can sign a node certificate with the node CA key. Root on the host also controls the agent, so the key adds no new risk.
- The host server is separate from the SPIRE server of part 3. A gateway in k3s cannot trust the SVIDs of the host until a later decision connects the two.

## Checks of the owner

`spire-server agent list` does not show these facts. The owner runs each check on the host after the install.

1. `spire-server --version` prints `1.16.0`.
2. `ss -ltnH 'sport = :8081'` prints one line with the local address `127.0.0.1:8081`.
3. `systemctl show -p User --value spire-server spire-agent` prints `spire-server`, then `spire-agent`.
4. `sudo stat -c '%U %a %n' /etc/spire/node-ca/node-ca.key /etc/spire/agent/node.key` prints `root 600` for the CA key and `spire-agent 600` for the node key.
5. `openssl verify -CAfile node-ca.crt node.crt` prints `OK`. `openssl x509 -noout -text` shows `prime256v1` for both, 5 years for the CA and 1 year for the node certificate.
6. An agent with a self-signed certificate (CN `<host>`) fails to attest. The spec check still passes.
7. `spire-server agent list -output json | lib/hooks/check-spec/spiffe.py code/agent-workload-identity/host/spec.yaml` exits 0. It also exits 0 after `systemctl restart spire-agent`.
