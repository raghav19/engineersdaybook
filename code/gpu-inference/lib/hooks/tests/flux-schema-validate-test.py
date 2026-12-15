#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests flux-schema-validate.sh and .fluxschema.yml with sample manifests. prek runs it when the check or this test changes."""

import subprocess
import sys
from pathlib import Path

script = Path(__file__).parent.parent / "flux-schema-validate.sh"
fixtures = Path(__file__).parent / "flux-schema-validate"

# One row for each fixture folder: (folder, expected result, text in the output).
# The text makes sure that a fail has the expected cause, not a network error.
CASES = [
    ("good-deployment", "pass", "Valid: 1"),
    ("unknown-field", "fail", "additional properties 'replica' not allowed"),
    ("karpenter-restricted-label", "fail", 'label "karpenter.sh/nodepool" is restricted'),
    ("aigateway-skipped", "pass", "Skipped: 1"),
    ("misspelled-kind", "fail", 'no schema for kind "Deploymnet"'),
]


def main() -> None:
    failed = []

    # Each fixture folder must give the expected result and the expected text.
    for folder, want, text in CASES:
        result = subprocess.run([str(script), str(fixtures / folder)], capture_output=True, text=True, check=False)
        got = "pass" if result.returncode == 0 else "fail"
        output = result.stdout + result.stderr
        if got != want or text not in output:
            failed.append(f"{folder}: want {want} with {text!r}, got {got}:\n{output}")

    # Print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
