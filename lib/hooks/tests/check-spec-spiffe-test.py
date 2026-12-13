#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-spec/spiffe.py with sample SPIRE output and sample specs. prek runs it when the check changes."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).parent.parent / "check-spec" / "spiffe.py"

ID = "spiffe://mcp.local/spire/agent/x509pop/cn/omarchy"
SELECTORS = ["x509pop:subject:cn:omarchy", "x509pop:san:github-id:raghav19"]
FIELDS = {"attestation_type": "x509pop", "can_reattest": True, "banned": False, "selectors": SELECTORS}
SPEC = {"node-attestation": {"agents": {ID: FIELDS}}}


def agent(path: str = "/spire/agent/x509pop/cn/omarchy", **fields: object) -> dict:
    """Return one agent as `spire-server agent list -output json` prints it."""
    return {
        "id": {"trust_domain": "mcp.local", "path": path},
        "attestation_type": "x509pop",
        "x509svid_serial_number": "1f3a",
        # protojson prints an int64 as a string.
        "x509svid_expires_at": "1797300000",
        # The fingerprint and the serial number change with each certificate. The spec cannot name them.
        "selectors": [
            {"type": "x509pop", "value": "ca:fingerprint:9b2c"},
            {"type": "x509pop", "value": "san:github-id:raghav19"},
            {"type": "x509pop", "value": "serialnumber:04d1"},
            {"type": "x509pop", "value": "subject:cn:omarchy"},
        ],
        "banned": False,
        "can_reattest": True,
        "agent_version": "1.16.0",
        **fields,
    }


def report(*agents: dict) -> dict:
    """Return the output of `spire-server agent list -output json`."""
    return {"agents": list(agents), "next_page_token": ""}


def check(stdin: dict | str, spec: object = SPEC) -> tuple[str, str]:
    """Run spiffe.py on the spec and the SPIRE output. Return pass or fail, and the message."""
    # Step 1: write the spec to a file. JSON is also valid YAML.
    with tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False) as file:
        json.dump(spec, file)

    # Step 2: run the check, then delete the spec file.
    text = stdin if isinstance(stdin, str) else json.dumps(stdin)
    result = subprocess.run([str(script), file.name], input=text, capture_output=True, text=True, check=False)
    Path(file.name).unlink()
    return ("pass" if result.returncode == 0 else "fail"), result.stderr


def main() -> None:
    good = report(agent())
    other = agent(path="/spire/agent/x509pop/cn/sandbox-dev")

    # Step 1: one row for each case: (expected result, case, SPIRE output, spec).
    cases = [
        ("pass", "SPIRE matches the spec, with more fields and selectors", good, SPEC),
        ("pass", "the selectors come in another order", report(agent(selectors=agent()["selectors"][::-1])), SPEC),
        ("fail", "a field differs", report(agent(attestation_type="join_token")), SPEC),
        ("fail", "a field of the spec is missing", report({k: v for k, v in agent().items() if k != "banned"}), SPEC),
        ("fail", "a boolean is not a number", good, {"node-attestation": {"agents": {ID: {"can_reattest": 1}}}}),
        ("fail", "a selector of the spec is missing", report(agent(selectors=agent()["selectors"][:2])), SPEC),
        ("fail", "the agent of the spec is missing", report(), SPEC),
        ("fail", "SPIRE has an agent that the spec does not name", report(agent(), other), SPEC),
        ("fail", "the agent has another ID", report(other), SPEC),
        ("fail", "the spec has an unknown block", good, {**SPEC, "workload-attestation": {}}),
        ("fail", "the block has an unknown key", good, {"node-attestation": {"agents": {ID: FIELDS}, "agent": {}}}),
        ("fail", "agents is not a map", good, {"node-attestation": {"agents": [ID]}}),
        ("fail", "the fields of an agent are not a map", good, {"node-attestation": {"agents": {ID: None}}}),
        ("fail", "the input is not JSON", "Found 1 attested agent", SPEC),
    ]

    # Step 2: run each case, and keep the cases with a wrong result.
    failed = [f"{case}: want {want}" for want, case, stdin, spec in cases if check(stdin, spec)[0] != want]

    # Step 3: the message must name the path and both values.
    _, message = check(report(agent(attestation_type="join_token")))
    if f'node-attestation.agents.{ID}.attestation_type: want "x509pop", got "join_token"' not in message:
        failed.append(f"message of a field that differs: {message.strip()}")

    # Step 4: print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
