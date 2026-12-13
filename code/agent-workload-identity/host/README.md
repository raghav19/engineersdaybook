# SPIRE node attestation on the host

A SPIRE server and a SPIRE agent run on the host as system units. The agent proves the host with `x509pop`. [ADR 0003](../docs/adr/0003-the-host-runs-its-own-spire-server.md) has the decisions. [`spec.yaml`](spec.yaml) has the end state.

| File | What |
|---|---|
| `make-node-ca.sh` | Makes the node CA once, then a node certificate |
| `server.conf`, `agent.conf` | The configs |
| `spire-server.service`, `spire-agent.service` | The system units |
| `mock.sh` | Runs all of it in a temp folder, with throwaway keys. Prints the agent records. |
| `tests/mock-test.sh` | Compares the mock with `spec.yaml` |

## Install on the host

Run each step from this folder, in a clone at the pushed branch. Do the check before the next step.

1. Get SPIRE and run the mock. `mock.sh` downloads the release, checks its sha256 and keeps it in `.cache/`.

   ```sh
   tests/mock-test.sh
   sudo install -m 0755 .cache/spire-1.16.0/bin/spire-server .cache/spire-1.16.0/bin/spire-agent /usr/local/bin/
   ```

   Check: `spire-server --version` prints `1.16.0`.

2. Make the two users.

   ```sh
   sudo useradd --system --no-create-home --shell /usr/sbin/nologin spire-server
   sudo useradd --system --no-create-home --shell /usr/sbin/nologin spire-agent
   ```

   Check: `id spire-server` and `id spire-agent` print a user.

3. Make the node CA and the node certificate. The node CA key stays in `/etc/spire/node-ca/`.

   ```sh
   sudo ./make-node-ca.sh /etc/spire/node-ca "$(hostname -s | tr '[:upper:]' '[:lower:]')"
   sudo install -d /etc/spire/server /etc/spire/agent
   sudo cp /etc/spire/node-ca/node-ca.crt /etc/spire/server/
   sudo mv /etc/spire/node-ca/node.key /etc/spire/node-ca/node.crt /etc/spire/agent/
   sudo chown spire-agent /etc/spire/agent/node.key
   ```

   Check: the script prints `node.crt: OK`.

4. Install the configs and the units. Start the server.

   ```sh
   sudo install -m 0644 server.conf /etc/spire/server/
   sudo install -m 0644 agent.conf /etc/spire/agent/
   sudo install -m 0644 spire-server.service spire-agent.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now spire-server
   ```

   Check: `sudo -u spire-server spire-server healthcheck -socketPath /run/spire-server/api.sock` prints `Server is healthy.`

5. Export the server bundle for the first start of the agent.

   ```sh
   sudo -u spire-server spire-server bundle show -format pem -socketPath /run/spire-server/api.sock | sudo tee /etc/spire/agent/bundle.pem > /dev/null
   ```

   Check: `head -1 /etc/spire/agent/bundle.pem` prints `-----BEGIN CERTIFICATE-----`.

6. Start the agent.

   ```sh
   sudo systemctl enable --now spire-agent
   ```

   Check: `sudo -u spire-agent spire-agent healthcheck -socketPath /run/spire-agent/api.sock` prints `Agent is healthy.`

7. Compare SPIRE with the spec. Run it from the root of the clone.

   ```sh
   sudo -u spire-server spire-server agent list -output json -socketPath /run/spire-server/api.sock | lib/hooks/check-spec/spiffe.py code/agent-workload-identity/host/spec.yaml
   ```

   Check: the command prints nothing and exits 0. Then do the checks of the owner in ADR 0003.

## A new node certificate

Do it before the node certificate expires, once a year. Step 3 again makes only a new node certificate, because the node CA exists. Then run `sudo systemctl restart spire-agent`. The agent ID stays the same.
