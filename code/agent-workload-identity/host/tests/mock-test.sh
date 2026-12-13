#!/usr/bin/env bash
# Runs mock.sh and compares its agent records with spec.yaml (lib/hooks/check-spec/spiffe.py).
# usage: mock-test.sh
# Case 1: the host name of the spec passes. Case 2: a wrong host name must fail.
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
check=$(git -C "$here" rev-parse --show-toplevel)/lib/hooks/check-spec/spiffe.py

if ! "$here/mock.sh" | "$check" "$here/spec.yaml"; then
    echo "FAIL: the mock of the host does not match spec.yaml" >&2
    exit 1
fi
if "$here/mock.sh" other 2>/dev/null | "$check" "$here/spec.yaml" 2>/dev/null; then
    echo "FAIL: an agent with the wrong host name matches spec.yaml" >&2
    exit 1
fi
echo "PASS: the mock matches spec.yaml, and a wrong host name fails"
