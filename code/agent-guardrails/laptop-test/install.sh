#!/bin/bash
# Installs the laptop test of #878. Each name has "guardrails-test" or "agent-test", and remove.sh removes all of it.
# It does not change .dev/, your Podman or your Claude. Run it as your normal user.
set -euo pipefail
cd "$(dirname "$0")"
lib=/usr/local/lib/guardrails-test
etc=/etc/guardrails-test
state=/var/lib/guardrails-test
nono=/usr/local/lib/dev-agent/bin/nono
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

if [ -e "$lib" ] || [ -e "$etc" ] || [ -e "$state" ] || getent passwd guardrails-test agent-test-1 agent-test-2; then
    echo "A folder or a user of the test is already there. If it comes from this test, run ./remove.sh first."
    exit 1
fi

echo "1. Download SPIRE and OpenBao, and check each SHA-256"
curl -fsSL -o "$tmp/spire.tar.gz" \
    https://github.com/spiffe/spire/releases/download/v1.17.0/spire-1.17.0-linux-amd64-musl.tar.gz &
curl -fsSL -o "$tmp/bao.tar.gz" \
    https://github.com/openbao/openbao/releases/download/v2.7.4/openbao_2.7.4_linux_amd64.tar.gz &
wait
sha256sum --check --quiet <<SUMS
2ffa4098362be3206c59c6c9a3bea0a04ad16f72f69075e864c1559a3aafa318  $tmp/spire.tar.gz
07da74902ea02b35acf06dd5e446e02fd8dd982f82ca06a0ae6c4e27a38d0cd4  $tmp/bao.tar.gz
SUMS
tar -xzf "$tmp/spire.tar.gz" -C "$tmp" --strip-components=1
tar -xzf "$tmp/bao.tar.gz" -C "$tmp/bin" bao

echo "2. Make the users. No password works for them"
sudo -vp "Your password, to install the test: "
sudo useradd --system --no-create-home --shell /usr/sbin/nologin guardrails-test
for user in agent-test-1 agent-test-2; do
    sudo useradd --create-home --shell /usr/sbin/nologin "$user"
    sudo chmod 0700 "/home/$user"
done

echo "3. Copy the programs and the configs. Only root can change them"
sudo install -d "$lib/bin" "$etc"
sudo install -m 0755 "$nono" "$tmp/bin/spire-server" "$tmp/bin/spire-agent" "$tmp/bin/bao" "$lib/bin/"
sudo install -m 0755 claude-start "$lib/"
sudo install -m 0644 nono.json other-profile.json "$lib/"
sudo install -m 0644 server.conf agent.conf bao.hcl "$etc/"
sudo install -m 0644 guardrails-test-*.service /run/systemd/system/
sudo install -d -o guardrails-test -m 0700 "$state" "$state/server" "$state/agent" "$state/bao"

# The last rule that matches wins, so the file name starts with zz.
echo "4. Add the sudo rule: one script, one user, no password"
echo "$USER ALL=(agent-test-1) NOPASSWD: $lib/claude-start" > "$tmp/sudoers"
sudo visudo --check --quiet --file="$tmp/sudoers"
sudo install -m 0440 "$tmp/sudoers" /etc/sudoers.d/zz-guardrails-test

echo "5. Make the certificate of the laptop, with the GitHub ID 1"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -noenc -days 7 \
    -keyout "$tmp/ca.key" \
    -out "$tmp/ca.crt" \
    -subj "/CN=test CA" 2> /dev/null
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -noenc -days 7 \
    -keyout "$tmp/node.key" \
    -out "$tmp/node.crt" \
    -subj "/CN=laptop-1" \
    -CA "$tmp/ca.crt" \
    -CAkey "$tmp/ca.key" \
    -addext basicConstraints=critical,CA:FALSE \
    -addext keyUsage=critical,digitalSignature \
    -addext subjectAltName=URI:x509pop://agents.engineersdaybook.io/github-id/1 2> /dev/null
sudo install -m 0644 "$tmp/ca.crt" "$etc/node-ca.crt"
sudo install -m 0644 "$tmp/node.crt" "$etc/node.crt"
sudo install -m 0400 -o guardrails-test "$tmp/node.key" "$etc/node.key"

echo "6. Make the unseal key. Only the encrypted form goes to the disk"
openssl rand 32 | sudo systemd-creds encrypt --with-key=tpm2 --name=unseal - "$etc/unseal.cred"

echo "7. Start the SPIRE server, and register the laptop and the agent"
sudo systemctl daemon-reload
sudo systemctl start guardrails-test-server
spire=(sudo -u guardrails-test "$lib/bin/spire-server")
socket=(-socketPath /run/guardrails-test-server/api.sock)
for _ in $(seq 40); do
    "${spire[@]}" healthcheck "${socket[@]}" > /dev/null 2>&1 && break
    sleep 0.25
done
"${spire[@]}" bundle show "${socket[@]}" | sudo tee "$etc/bundle.pem" > /dev/null
id=spiffe://agents.engineersdaybook.io
"${spire[@]}" entry create "${socket[@]}" \
    -node \
    -spiffeID "$id/laptop/1" \
    -selector x509pop:san:github-id:1 > /dev/null
"${spire[@]}" entry create "${socket[@]}" \
    -parentID "$id/laptop/1" \
    -spiffeID "$id/user/1/agent/claude" \
    -selector unix:user:agent-test-1 \
    -selector "unix:path:$lib/bin/nono" \
    -selector "unix:sha256:$(sha256sum "$lib/bin/nono" | cut -d ' ' -f 1)" > /dev/null

echo "8. Start the SPIRE agent and OpenBao"
sudo systemctl start guardrails-test-agent guardrails-test-bao
echo "Installed. Now run ./check.py"
