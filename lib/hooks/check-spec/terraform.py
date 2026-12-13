#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3", "python-hcl2==8.2.0"]
# ///
"""check-spec/terraform: compare the plans of terraform test with the spec that the owner approves.

usage: terraform test -json -verbose | terraform.py <spec.yaml>
Test: ../tests/check-spec-terraform-test.py

The spec sits in the folder of the component. The owner approves it, and the agent does not change it.
  resources: the end state, as {address: values}. Each key is an argument of the registry page of the resource.
             A resource can also have lifecycle, for example {prevent_destroy: true}. It comes from the .tf files.
  terraform: optional. The terraform block of the .tf files, for example {backend: {s3: {use_lockfile: true}}}.
A plan does not show lifecycle or the terraform block, so the check reads them from the .tf files of the folder.

The rules:
  - The plans have each resource of the spec, and no other managed resource.
  - Each value of the spec is in the planned values of its resource. Other keys can have any value.
  - A list item matches the item at the same place. A JSON string, for example a policy, is compared as data.
Prints each difference with its path, and exits 1.
"""

import json
import sys
from collections.abc import Iterator
from pathlib import Path
from typing import TextIO

import hcl2  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python
import yaml  # ty: ignore[import-not-found]
from hcl2.utils import SerializationOptions  # ty: ignore[import-not-found]

# Block names without quotes, with no comments, and each block as a list of maps.
HCL = SerializationOptions(with_comments=False, explicit_blocks=False, strip_string_quotes=True)


def source(folder: Path) -> tuple[dict[str, dict], dict]:
    """Return the lifecycle block of each resource, as {type.name: lifecycle}, and the terraform block."""
    lifecycles, terraform = {}, {}
    for tf in sorted(folder.glob("*.tf")):
        with open(tf) as file:
            parsed = hcl2.load(file, serialization_options=HCL)
        for block in parsed.get("resource", []):
            for kind, names in block.items():
                for name, body in names.items():
                    # hcl2 gives each block as a list. A resource has one lifecycle block at most.
                    if "lifecycle" in body:
                        lifecycles[f"{kind}.{name}"] = body["lifecycle"][0]
        for block in parsed.get("terraform", []):
            for key, value in block.items():
                # A backend block occurs once. Give it as a map, not as a list of one map.
                if key == "backend":
                    value = value[0]
                terraform[key] = value
    return lifecycles, terraform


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
    if not isinstance(spec, dict):
        sys.exit(f"{spec_file}: the spec must be a map")
    for key in spec:
        if key not in ("resources", "terraform"):
            sys.exit(f"{spec_file}: unknown key {key}. The spec has resources and an optional terraform")
    wanted = spec.get("resources")
    if not isinstance(wanted, dict):
        sys.exit(f"{spec_file}: resources must be a map of address to values")
    wanted_terraform = spec.get("terraform", {})
    if not isinstance(wanted_terraform, dict):
        sys.exit(f"{spec_file}: terraform must be a map")

    # Step 3: read the lifecycle blocks and the terraform block from the .tf files next to the spec.
    lifecycles, terraform = source(Path(spec_file).parent)

    # Step 4: compare each resource of the plans with the spec.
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
            # aws_subnet.private["az1"] has the block of aws_subnet.private, so remove the index.
            # shortcut: a resource in a module gets no lifecycle, add module paths when a component uses a module.
            resource = address.split("[")[0]
            values = dict(values)
            values["lifecycle"] = lifecycles.get(resource)
            found = diff(wanted[address], values, address)
            if found:
                bad.add(found)

    # Step 5: each resource of the spec must be in a plan.
    # One test run can plan only a part of the component.
    for address in wanted:
        if address not in seen:
            bad.add(f"{address}: in the spec, but in no plan")

    # Step 6: compare the terraform block, when the spec has one.
    found = diff(wanted_terraform, terraform, "terraform")
    if found:
        bad.add(found)

    # Step 7: print each difference, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
