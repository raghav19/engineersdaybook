#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3", "python-hcl2==8.2.0"]
# ///
"""check-spec/terraform-plan: compare the plans of terraform test and the .tf files with a Terraform spec.

usage: terraform test -json -verbose | terraform-plan.py <spec.yaml> <values.yaml>
  values.yaml: the config values that config-builder writes.
Test: ../tests/check-spec-terraform-plan-test.py
Run terraform-schema.py first. It checks the shape of the spec, and its docstring gives the keys.

The check:
  - The plans have each resource of the spec, and no other managed resource.
  - Each value of the spec is in the planned values of its resource. Other keys can have any value.
  - ${var.<name>} gets the config value. ${<address>.<attribute>} gets the value of the same plan.
  - A list item matches the item at the same place. A JSON string, for example a policy, is compared as data.
  - A plan does not show lifecycle or the terraform block, so the check reads them from the .tf files.
Prints each difference with its path, and exits 1.
"""

import json
import re
import sys
from collections.abc import Iterator
from pathlib import Path
from typing import TextIO

import hcl2  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python
import yaml  # ty: ignore[import-not-found]
from hcl2.utils import SerializationOptions  # ty: ignore[import-not-found]

# Block names without quotes, with no comments, and each block as a list of maps.
HCL = SerializationOptions(with_comments=False, explicit_blocks=False, strip_string_quotes=True)
# ${...} in a spec value, and an address with an optional index, then the attribute.
REFERENCE = re.compile(r"\$\{([^}]+)\}")
ADDRESS = re.compile(r"([a-z0-9_]+\.[A-Za-z0-9_-]+(?:\[[^\]]+\])?)\.(.+)")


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


def planned(stream: TextIO) -> Iterator[tuple[str, dict | None, dict[str, dict]]]:
    """Yield (address, planned values, all planned values of the same plan) for each managed resource."""
    # terraform test prints one JSON message on each line. Only a test_plan message has a plan.
    for line in stream:
        message = json.loads(line)
        if message.get("type") != "test_plan":
            continue
        plan = {}
        for change in message["test_plan"].get("resource_changes", []):
            # Skip data sources: they read AWS and make nothing. A planned delete has no values.
            if change["mode"] == "managed":
                plan[change["address"]] = change["change"].get("after")
        for address, values in plan.items():
            yield address, values, plan


def lookup(reference: str, config: dict, plan: dict[str, dict]) -> object:
    """Return the value of one reference: a config value, or a value of the plan. Return None when it is not known."""
    if reference.startswith("var."):
        value, keys = config, reference.split(".")[1:]
    else:
        match = ADDRESS.fullmatch(reference)
        if not match:
            return None
        value, keys = plan.get(match[1]), match[2].split(".")
    for key in keys:
        if not isinstance(value, dict):
            return None
        value = value.get(key)
    return value


def resolve(want: object, config: dict, plan: dict[str, dict]) -> object:
    """Return want with the value of each ${...}. A value that is not known stays as ${...}, so the diff shows it."""
    if isinstance(want, dict):
        return {key: resolve(value, config, plan) for key, value in want.items()}
    if isinstance(want, list):
        return [resolve(value, config, plan) for value in want]
    if not isinstance(want, str):
        return want

    # A whole value keeps its type, for example a map.
    whole = REFERENCE.fullmatch(want)
    if whole:
        value = lookup(whole[1], config, plan)
        if value is None:
            return want
        return value

    # A part of a string becomes text.
    def text(match: re.Match) -> str:
        value = lookup(match[1], config, plan)
        if value is None:
            return match[0]
        return str(value)

    return REFERENCE.sub(text, want)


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


def check_plans(spec: dict, folder: Path, config: dict, stream: TextIO) -> set[str]:
    """Return each difference of the plans and the .tf files from the spec."""
    wanted = spec["resources"]
    # Step 1: read the lifecycle blocks and the terraform block from the .tf files next to the spec.
    lifecycles, terraform = source(folder)

    # Step 2: compare each resource of the plans with the spec.
    # A set keeps each difference once. Many test runs plan the same resource.
    seen, bad = set(), set()
    for address, values, plan in planned(stream):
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
            found = diff(resolve(wanted[address], config, plan), values, address)
            if found:
                bad.add(found)

    # Step 3: each resource of the spec must be in a plan.
    # One test run can plan only a part of the component.
    for address in wanted:
        if address not in seen:
            bad.add(f"{address}: in the spec, but in no plan")

    # Step 4: compare the terraform block, when the spec has one.
    found = diff(spec.get("terraform", {}), terraform, "terraform")
    if found:
        bad.add(found)
    return bad


def main() -> None:
    # Step 1: read the spec and the config values.
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    spec_file, values_file = sys.argv[1:]
    with open(spec_file) as file:
        spec = yaml.safe_load(file)
    with open(values_file) as file:
        config = yaml.safe_load(file) or {}

    # Step 2: compare the plans and the .tf files with the spec.
    bad = check_plans(spec, Path(spec_file).parent, config, sys.stdin)

    # Step 3: print each difference, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
