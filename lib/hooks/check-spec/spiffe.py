#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""check-spec/spiffe: compare the identities that SPIRE reports with the spec that the owner approves.

usage: spire-server agent list -output json | spiffe.py <spec.yaml>
Test: ../tests/check-spec-spiffe-test.py

The spec has one block for each function. Each field name comes from the
spire-api-sdk proto at the pinned SPIRE version. The CLI prints the same names.
  node-attestation:
    agents:
      <SPIFFE ID>: {<field>: <value>, selectors: [<type>:<value>, ...]}

The rules:
  - SPIRE has each agent of the spec, and no other agent.
  - Each field of the spec has the same value in SPIRE. Other fields can have any value.
  - Each selector of the spec is a selector of the agent. The agent can have more.
Prints each difference with its path, and exits 1.
"""

import json
import sys

import yaml  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python


def agents_of(report: dict) -> dict[str, dict]:
    """Return each agent of the SPIRE output by its SPIFFE ID."""
    agents = {}
    for agent in report.get("agents", []):
        agents[f"spiffe://{agent['id']['trust_domain']}{agent['id']['path']}"] = agent
    return agents


def compare(want: dict[str, dict], got: dict[str, dict], path: str) -> list[str]:
    """Return each difference between the agents of the spec and the agents of SPIRE."""
    bad = [f"{path}.{spiffe_id}: in the spec, but SPIRE has no such agent" for spiffe_id in want.keys() - got.keys()]
    bad += [f"{path}.{spiffe_id}: SPIRE has this agent, but the spec does not" for spiffe_id in got.keys() - want.keys()]

    for spiffe_id in want.keys() & got.keys():
        agent = got[spiffe_id]
        for field, value in want[spiffe_id].items():
            where = f"{path}.{spiffe_id}.{field}"
            if field == "selectors":
                # SPIRE lists them in any order. Some values change with each certificate.
                have = {f"{selector['type']}:{selector['value']}" for selector in agent.get("selectors", [])}
                bad += [f"{where}: want {json.dumps(item)}, SPIRE does not have it" for item in value if item not in have]
            # The type check stops a match of true with 1.
            elif type(agent.get(field)) is not type(value) or agent.get(field) != value:
                bad.append(f"{where}: want {json.dumps(value)}, got {json.dumps(agent.get(field))}")
    return bad


def main() -> None:
    # Step 1: read the spec.
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    spec_file = sys.argv[1]
    with open(spec_file) as file:
        spec = yaml.safe_load(file)

    # Step 2: check the shape of the spec. A typo in a key must fail.
    block = spec.get("node-attestation") if isinstance(spec, dict) and list(spec) == ["node-attestation"] else None
    wanted = block["agents"] if isinstance(block, dict) and list(block) == ["agents"] else None
    if not isinstance(wanted, dict) or not all(isinstance(fields, dict) for fields in wanted.values()):
        sys.exit(f"{spec_file}: the spec must be node-attestation.agents, a map of SPIFFE ID to fields")

    # Step 3: read the SPIRE output.
    try:
        report = json.load(sys.stdin)
    except json.JSONDecodeError:
        sys.exit("stdin: not JSON. Run spire-server agent list with -output json")

    # Step 4: print each difference, then exit 1 so that prek stops.
    bad = compare(wanted, agents_of(report), "node-attestation.agents")
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
