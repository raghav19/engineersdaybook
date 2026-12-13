#!/bin/sh
# Make the node CA once, then a new node certificate that it signs (ADR 0003).
# usage: make-node-ca.sh <folder> <host>
# Run it again for a new node certificate. It keeps the node CA of the folder.
set -eu
dir=$1
host=$2
umask 077
mkdir -p "$dir"
cd "$dir"

# Step 1: the node CA. A new CA would break the trust of the server, so make it only once.
if [ ! -f node-ca.key ]; then
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -noenc \
        -keyout node-ca.key \
        -out node-ca.crt \
        -days 1826 \
        -subj "/CN=node CA"
fi

# Step 2: the node key and the node certificate.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -noenc \
    -keyout node.key \
    -out node.crt \
    -days 365 \
    -subj "/CN=$host" \
    -CA node-ca.crt \
    -CAkey node-ca.key \
    -addext basicConstraints=critical,CA:FALSE \
    -addext keyUsage=critical,digitalSignature \
    -addext subjectAltName=URI:x509pop://mcp.local/github-id/raghav19
chmod 644 node-ca.crt node.crt
openssl verify -CAfile node-ca.crt node.crt
