#!/usr/bin/env bash
# Host side: writes the credentials of the AWS profile sandbox for the proxy. init.sh and its timer run it.
# Docs: docs/networking.md#the-aws-api
set -euo pipefail
# Must equal the secrets folder of init.sh and the file in policy/aws-config.
secrets="${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR is not set}/sandbox-secrets"

# secrets-cleanup deletes ca.crt when the sandbox stops. Then the timer has nothing to do.
[ -f "$secrets/ca.crt" ] || exit 0

# The profile has no MFA, so the timer needs no person.
# The CLI keeps its cached session only while more than 15 minutes remain.
# The default ACL gives the proxy read access. The mv stops a read of a part of the file.
aws configure export-credentials --profile sandbox --format process >"$secrets/AWS_CREDENTIALS.new"
mv "$secrets/AWS_CREDENTIALS.new" "$secrets/AWS_CREDENTIALS"
