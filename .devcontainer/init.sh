#!/usr/bin/env bash
# Host-side initializeCommand of devcontainer.json. It writes the CA and the tokens.
# Flow: docs/flows.md#start-flow
set -euo pipefail
cd "$(dirname "$0")"

credential="$HOME/.config/credstore.encrypted/bws-token"
# Must equal the secrets and CA mounts in compose.yaml.
secrets="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/sandbox-secrets"
# Host uids under rootless Docker: container uid N is host uid 100000 + N - 1 (docs/adr/0006-rootless-docker.md).
# Container uid 10001 of x-proxy in compose.yaml.
proxy_uid=110000
# Container uid 10002 of secrets-cleanup in compose.yaml.
cleanup_uid=110001
# Must equal the k3s CA mount in compose.yaml.
k3s_ca="$XDG_RUNTIME_DIR/sandbox-k3s-ca"

fail() {
    echo "sandbox: $1. See .devcontainer/README.md#prerequisites" >&2
    exit 1
}

# On rootful Docker, the proxy runs as uid 10001, and the ACLs below give it no access.
grep -q rootless <<<"$(docker info --format '{{.SecurityOptions}}')" ||
    fail "Docker is not rootless or does not run. Do docs/host-setup.md"
# The uids above and host/systemd/user/buildkit.service.d/sandbox-acl.conf need this range.
[ "$(getsubids "$USER")" = "0: $USER 100000 65536" ] ||
    fail "the subuid range is not 100000 65536. Do docs/host-setup.md#3-set-the-subuid-and-subgid-range"

# The BuildKit folder of the host, for compose.yaml. Compose reads .env in this folder, which cannot expand $XDG_RUNTIME_DIR.
# The user runs a rootless buildkitd. README.md#build-images-in-the-sandbox. The file holds no secret.
sock=$XDG_RUNTIME_DIR/buildkit/buildkitd.sock
[ -S "$sock" ] || fail "no BuildKit socket at $sock. Start a rootless buildkitd on the host"
# A buildkitd upgrade needs a restart of its service.
installed=$(buildkitd --version | cut -d' ' -f2-)
grep -qF "$installed" <<<"$(buildctl --addr "unix://$sock" debug info)" ||
    fail "buildkitd is not the installed version. Run: systemctl --user restart buildkit.service"
printf 'BUILDKIT_HOST_DIR=%s\n' "${sock%/*}" >.env

# A running proxy has its CA and tokens. Only a new proxy needs them.
if [ -n "$(docker compose -p sandbox -f compose.yaml ps -q --status running proxy)" ]; then
    exit 0
fi

# systemd-creds binds the file to this host and your user. README.md#prerequisites
token=$(systemd-creds --user decrypt --name=bws-token "$credential" -) ||
    fail "cannot open the Bitwarden token (step: decrypt)"

# The folder is in RAM, so a reboot empties it.
install -d -m 0700 "$secrets"
# The default ACL (d:) gives the proxy read access to each new file.
# An ACL adds one user without root. chown needs root.
setfacl -m "u:$proxy_uid:rx,d:u:$proxy_uid:r" "$secrets"
# Lets secrets-cleanup delete the files. It gets no read access to them.
setfacl -m "u:$cleanup_uid:rwx" "$secrets"

# A new CA for each new proxy. The agent trusts only ca.crt.
# Trap: a running agent can keep the old ca.crt. Stop the whole sandbox.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
    -subj '/CN=sandbox egress proxy CA' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -keyout "$secrets/ca.key" -out "$secrets/ca.crt" 2>/dev/null
# Trap: the key has mode 0600, which blocks the default ACL. This line fixes it.
setfacl -m "u:$proxy_uid:r" "$secrets/ca.key"
# The agent (uid 1000) reads the CA. The CA is public.
chmod 0644 "$secrets/ca.crt"

# The proxy trusts the k3s API with this CA. No k3s: the folder stays empty.
# The kubeconfig is readable (code/agent-ops/README.md). The k3s tls folder can be root-only.
install -d -m 0755 "$k3s_ca" && rm -f "$k3s_ca/server-ca.crt"
if [ -e /etc/rancher/k3s/k3s.yaml ]; then
    yq '.clusters[0].cluster.certificate-authority-data | @base64d' /etc/rancher/k3s/k3s.yaml >"$k3s_ca/server-ca.crt"
fi

# The Bitwarden access token stays in this script and in bws.
# Must equal the file sources in policy/agent.yaml.
# GH_TOKEN is not here: gh-app-token.sh writes it below.
names=(CLAUDE_CODE_OAUTH_TOKEN QWEN_API_KEY GITHUB_TOKEN KUBE_TOKEN)
if ! json=$(BWS_ACCESS_TOKEN=$token bws --config-file configs/bws.toml secret list --output json); then
    fail "bws cannot read the secrets (step: token)"
fi
unset token

# One file for each token. The default ACL gives the proxy read access.
for name in "${names[@]}"; do
    value=$(jq -r --arg key "$name" '.[] | select(.key == $key) | .value' <<<"$json")
    [ -n "$value" ] || fail "Bitwarden has no secret $name"
    # No newline at the end: iron-proxy uses the exact content of the file.
    printf '%s' "$value" >"$secrets/$name"
done

# The key of the reload API. Compose gives it to the proxy only.
printf 'IRON_MANAGEMENT_API_KEY=%s\n' "$(openssl rand -hex 32)" >"$secrets/proxy.env"

# The GitHub token of the agent: a token of the GitHub App engineersdaybook-agent. It lives 1 hour.
./gh-app-token.sh || fail "cannot make the GitHub App token (step: gh-app-token)"

# A transient systemd timer runs the script every 30 minutes. It needs no unit file.
# Docs: https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html
# A new transient unit needs a free name. These 2 lines remove the units of the last start.
systemctl --user stop sandbox-gh-app-token.timer 2>/dev/null || true
systemctl --user reset-failed sandbox-gh-app-token.service 2>/dev/null || true
systemd-run --user --unit=sandbox-gh-app-token --on-calendar='*:0/30' --setenv=PATH "$PWD/gh-app-token.sh" >/dev/null ||
    fail "cannot start the timer sandbox-gh-app-token (step: timer)"
# Without linger, systemd stops the timer when you log out. Then GitHub stops working after 1 hour.
if [ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" != "yes" ]; then
    echo "sandbox: the GitHub token timer stops when you log out. To keep it, run once: loginctl enable-linger" >&2
fi
