#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""check-names: check each AWS name in the plans of `terraform test` (ADR 0017).

usage: terraform test -json -verbose | check-names.py <module> <prefix>...
Test: tests/check-names-test.py

Reads the plan of each `run` from stdin. A plan of a mock test has the real names, with no AWS call.
Checks the `name`, `bucket` and `tags.Name` of each managed resource:
  - a name starts with one prefix: <project>-<account> or <project>-<env>
  - after the prefix, a name has each part only once: az1, not use1-az1
Prints each wrong name and exits 1.
"""

import json
import sys


def names(plan: dict) -> list[tuple[str, str]]:
    """Return (resource address, name) for each name in one plan."""
    found = []
    # Each resource_change is one resource of the plan, with its values after the change.
    for change in plan.get("resource_changes", []):
        after = change["change"].get("after")
        # Skip data sources: AWS owns their names. Skip a delete: it has no values after.
        if change["mode"] != "managed" or not after:
            continue
        # The three places of an AWS name. Most resources have only one of them.
        for value in (after.get("name"), after.get("bucket"), (after.get("tags") or {}).get("Name")):
            # Keep only names that the plan knows. An unknown value is not in the plan.
            if isinstance(value, str):
                found.append((change["address"], value))
    return found


def wrong(name: str, prefixes: list[str]) -> bool:
    """Return True when the name does not follow ADR 0017."""
    for prefix in prefixes:
        # Rule 1: the name is the prefix, or the prefix and then - or /.
        # The / is for ECR repos and secrets, for example gpu-inference-dev-use1/vllm.
        if name == prefix:
            return False
        if name.startswith((prefix + "-", prefix + "/")):
            # Rule 2: the rest of the name must not have a part two times.
            # This finds use1-private-use1-az1. The name must have az1.
            parts = name[len(prefix) + 1 :].replace("/", "-").split("-")
            return len(parts) != len(set(parts))
    return True


def main() -> None:
    # Step 1: read the arguments from terraform-test.sh. It gets the prefixes from the folders in accounts/.
    # An account and an env can have the same name, for example dev. Keep each prefix once.
    module, prefixes = sys.argv[1], list(dict.fromkeys(sys.argv[2:]))
    # With no prefix, no name can pass. Stop with the cause.
    if not prefixes:
        sys.exit(f"{module}: no name prefix. terraform-test.sh finds none in accounts/ (ADR 0017, ADR 0018).")

    # Step 2: read the output of terraform test, one JSON message on each line.
    # A set keeps each wrong name once. Many runs plan the same resource.
    bad = set()
    for line in sys.stdin:
        message = json.loads(line)
        # Only a test_plan message has a plan. Skip the test results and the other messages.
        if message.get("type") != "test_plan":
            continue
        # Get each name of this plan, with the address of its resource.
        for address, name in names(message["test_plan"]):
            # Keep the names that break rule 1 or rule 2 of wrong().
            if wrong(name, prefixes):
                bad.add(f"{address}: {name}")

    # Step 3: print each wrong name, then exit 1 so that prek stops.
    want = " or ".join(f"{prefix}-<what>" for prefix in prefixes)
    for item in sorted(bad):
        print(f"{module}: wrong name, want {want} (ADR 0017): {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
