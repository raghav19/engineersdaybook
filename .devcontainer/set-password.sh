#!/usr/bin/env bash
# Sets or changes the password of the Bitwarden access token. Run it on the host.
set -euo pipefail

# Must equal the credential and age paths in init.sh.
credential="$HOME/.config/credstore.encrypted/bws-token"
age=/usr/bin/age
new="$credential.new"
fail() { echo "sandbox: $1" >&2; exit 1; }

[ -x "$age" ] || fail "$age is missing. Install the package age"
[ -t 0 ] || fail "run this in a terminal"
# Ctrl-C at a password prompt leaves typing hidden, so restore the terminal.
tty_state=$(stty -g)
trap 'stty "$tty_state"; rm -f "$new"' EXIT

if [ -f "$credential" ]; then
    stored=$(systemd-creds --user decrypt --name=bws-token "$credential" -) || fail "cannot read $credential"
    case $stored in
        '-----BEGIN AGE ENCRYPTED FILE-----'*)
            echo 'First, the current password.'
            token=$(printf '%s\n' "$stored" | "$age" -d) || fail "wrong password. Nothing changed" ;;
        *) token=$stored ;;
    esac
else
    read -rsp 'Bitwarden access token> ' token
    echo
fi
[ -n "$token" ] || fail "the token is empty. Nothing changed"

mkdir -p "${credential%/*}"
echo 'Now the new password, two times.'
# The old file stays until the new one is complete.
printf '%s' "$token" | "$age" -p -a | systemd-creds --user encrypt --name=bws-token - "$new" ||
    fail "no password was set. Nothing changed"
chmod 0400 "$new"
mv -f "$new" "$credential"
echo 'sandbox: the password is set.'
