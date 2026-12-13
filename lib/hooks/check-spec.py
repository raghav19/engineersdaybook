#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""check-spec: compare the result that a tool builds with the spec that the owner approves.

usage: <tool output> | check-spec.py <spec.yaml>
Test: tests/check-spec-test.py

The spec has two keys. The owner approves it, and the agent does not change it.
  adapter:   the tool that builds the result, for example terraform. Its reader is adapters/<adapter>.py.
  resources: the end state, as {address: values}.

The rules:
  - The output has each resource of the spec, and no other resource.
  - Each value of the spec is in the values of its resource. Other keys can have any value.
  - A list item matches the item at the same place. A JSON string, for example a policy, is compared as data.
Prints each difference with its path, and exits 1.
"""

import importlib
import json
import sys
from pathlib import Path

import yaml  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python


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

    # Step 2: find the reader of the tool in adapters/, next to this script.
    adapter = spec.get("adapter") if isinstance(spec, dict) else None
    if not isinstance(adapter, str) or not (Path(__file__).parent / "adapters" / f"{adapter}.py").is_file():
        sys.exit(f"{spec_file}: set adapter to the name of a file in lib/hooks/adapters/")
    if not isinstance(spec.get("resources"), dict):
        sys.exit(f"{spec_file}: resources must be a map of address to values")
    reader, wanted = importlib.import_module(f"adapters.{adapter}"), spec["resources"]

    # Step 3: compare each resource of the output with the spec.
    # A set keeps each difference once. Many test runs plan the same resource.
    seen, bad = set(), set()
    for address, values in reader.read(sys.stdin):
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

    # Step 4: each resource of the spec must be in the output.
    # One test run can build only a part of the result.
    bad |= {f"{address}: in the spec, but in no output" for address in wanted.keys() - seen}

    # Step 5: print each difference, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
