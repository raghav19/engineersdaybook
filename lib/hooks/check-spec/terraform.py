#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""check-spec/terraform: compare the plans of terraform test with the spec that the owner approves.

usage: terraform test -json -verbose | terraform.py <spec.yaml>
Test: ../tests/check-spec-terraform-test.py

The spec has one key. The owner approves it, and the agent does not change it.
  resources: the end state, as {address: values}. Each key is an argument of the registry page of the resource.

The rules:
  - The plans have each resource of the spec, and no other managed resource.
  - Each value of the spec is in the planned values of its resource. Other keys can have any value.
  - A list item matches the item at the same place. A JSON string, for example a policy, is compared as data.
Prints each difference with its path, and exits 1.
"""

import json
import sys
from collections.abc import Iterator
from typing import TextIO

import yaml  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python


def planned(stream: TextIO) -> Iterator[tuple[str, dict | None]]:
    """Yield (address, planned values) for each managed resource. A planned delete has no values."""
    # terraform test prints one JSON message on each line. Only a test_plan message has a plan.
    for line in stream:
        message = json.loads(line)
        if message.get("type") != "test_plan":
            continue
        for change in message["test_plan"].get("resource_changes", []):
            # Skip data sources: they read AWS and make nothing.
            if change["mode"] == "managed":
                yield change["address"], change["change"].get("after")


def diff(want: object, got: object, path: str) -> str | None:
    """Return the first value of want that is not in got. Return None when all values match."""
    # A policy is a JSON string in the output. The spec has it as data.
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
    """Return one difference as 'path: want X, got Y'."""
    return f"{path}: want {json.dumps(want)}, got {json.dumps(got)}"


def main() -> None:
    # Step 1: read the spec.
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    spec_file = sys.argv[1]
    with open(spec_file) as file:
        spec = yaml.safe_load(file)

    # Step 2: check the shape of the spec. A typo in a key must fail.
    wanted = spec.get("resources") if isinstance(spec, dict) and list(spec) == ["resources"] else None
    if not isinstance(wanted, dict):
        sys.exit(f"{spec_file}: the spec must be resources, a map of address to values")

    # Step 3: compare each resource of the plans with the spec.
    # A set keeps each difference once. Many test runs plan the same resource.
    seen, bad = set(), set()
    for address, values in planned(sys.stdin):
        seen.add(address)
        if address not in wanted:
            bad.add(f"{address}: not in the spec")
        # A delete has no values.
        elif values is None:
            bad.add(f"{address}: planned delete")
        else:
            found = diff(wanted[address], values, address)
            if found:
                bad.add(found)

    # Step 4: each resource of the spec must be in a plan.
    # One test run can plan only a part of the component.
    bad |= {f"{address}: in the spec, but in no plan" for address in wanted.keys() - seen}

    # Step 5: print each difference, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
