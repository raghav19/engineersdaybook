#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""check-spec: compare the plans of `terraform test` with the spec of the component.

usage: terraform test -json -verbose | check-spec.py <component> <spec.yaml>
Test: tests/check-spec-test.py

The spec is components/<name>/spec.yaml. The owner approves it.
  - The plans have each resource of the spec, and no other managed resource.
  - Each value of the spec is in the planned values of its resource. Other keys can have any value.
  - A list item matches the item at the same place. A JSON string, for example a policy, is compared as data.
Prints the first difference of each resource, with its path, and exits 1.
"""

import json
import sys

import yaml  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python


def diff(want: object, got: object, path: str) -> str | None:
    """Return the first value of want that is not in got. Return None when all values match."""
    # A policy is a JSON string in the plan. The spec has it as data.
    if isinstance(want, dict | list) and isinstance(got, str):
        try:
            got = json.loads(got)
        except json.JSONDecodeError:
            return differs(path, want, got)

    # A map: compare each key of the spec. A missing key is None.
    if isinstance(want, dict):
        if not isinstance(got, dict):
            return differs(path, want, got)
        for key, value in want.items():
            found = diff(value, got.get(key), f"{path}.{key}")
            if found:
                return found
        return None

    # A list: compare each item with the item at the same place.
    if isinstance(want, list):
        if not isinstance(got, list) or len(got) < len(want):
            return differs(path, want, got)
        for index, value in enumerate(want):
            found = diff(value, got[index], f"{path}[{index}]")
            if found:
                return found
        return None

    # A single value. The type check stops a match of true with 1.
    if type(want) is type(got) and want == got:
        return None
    return differs(path, want, got)


def differs(path: str, want: object, got: object) -> str:
    """Return one difference as 'path: want X, planned Y'."""
    return f"{path}: want {json.dumps(want)}, planned {json.dumps(got)}"


def main() -> None:
    # Step 1: read the arguments from terraform-test.sh.
    component, spec_file = sys.argv[1], sys.argv[2]
    with open(spec_file) as file:
        spec = yaml.safe_load(file)["resources"]

    # Step 2: read the output of terraform test, one JSON message on each line.
    # A set keeps each difference once. Many runs plan the same resource.
    seen, bad = set(), set()
    for line in sys.stdin:
        message = json.loads(line)
        # Only a test_plan message has a plan. Skip the test results and the other messages.
        if message.get("type") != "test_plan":
            continue
        for change in message["test_plan"].get("resource_changes", []):
            # Skip data sources: they read AWS and make nothing.
            if change["mode"] != "managed":
                continue
            address, after = change["address"], change["change"].get("after")
            seen.add(address)
            if address not in spec:
                bad.add(f"{address}: not in the spec")
            # A delete has no values after.
            elif after is None:
                bad.add(f"{address}: planned delete")
            else:
                found = diff(spec[address], after, address)
                if found:
                    bad.add(found)

    # Step 3: each resource of the spec must be in a plan.
    # A run can plan a part of the component, so one plan can miss a resource.
    bad |= {f"{address}: in the spec, but in no plan" for address in spec.keys() - seen}

    # Step 4: print each difference, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{component}: {item} (components/{component}/spec.yaml)", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
