#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3", "python-hcl2==8.2.0"]
# ///
"""check-spec/terraform: compare the spec that the owner approves with the provider schema and the plans of terraform test.

usage: terraform.py <spec.yaml> <schema.json>                                          spec mode
       terraform test -json -verbose | terraform.py <spec.yaml> <schema.json> <values.yaml>   full mode
  schema.json: the output of terraform providers schema -json.
  values.yaml: the config values that config-builder writes.
Test: ../tests/check-spec-terraform-test.py

The spec sits in the folder of the component. The owner approves it, and the agent does not change it.
  resources: the end state, as {address: values}. Each key is an argument of the registry page of the resource.
             A resource can also have lifecycle, for example {prevent_destroy: true}. It comes from the .tf files.
             A value can be ${var.<name>} for a config value, or ${<address>.<attribute>} for a reference.
  terraform: optional. The terraform block of the .tf files, for example {backend: {s3: {use_lockfile: true}}}.
  inputs:    optional. The rule of each config value, as {<name>: <rule id>}. The rules are in terraform-rules.yaml.
  open:      optional. The values that only the owner can give. The check fails while the list has an entry.
A plan does not show lifecycle or the terraform block, so the check reads them from the .tf files of the folder.

The spec mode, before the code exists:
  - Each key of a resource is an argument of the provider schema. The rules secret and aws-sets stop a key.
  - Each ${var.<name>} has its rule in inputs. Each ${<address>.<attribute>} names a resource of the spec.
The full mode does the spec mode, then compares the plans:
  - The plans have each resource of the spec, and no other managed resource.
  - Each value of the spec is in the planned values of its resource. Other keys can have any value.
  - ${var.<name>} gets the config value. ${<address>.<attribute>} gets the value of the same plan.
  - A list item matches the item at the same place. A JSON string, for example a policy, is compared as data.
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
RULES = Path(__file__).parent / "terraform-rules.yaml"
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
        # Skip data sources: they read AWS and make nothing. A planned delete has no values.
        changes = [c for c in message["test_plan"].get("resource_changes", []) if c["mode"] == "managed"]
        plan = {c["address"]: c["change"].get("after") for c in changes}
        for address, values in plan.items():
            yield address, values, plan


def broken(path: str, rule: dict) -> str:
    """Return the error of one rule, with its ask and its place."""
    return f"{path}: rule {rule['id']}: {rule['ask']} Place: {rule['place']}"


def strings(value: object, path: str) -> Iterator[tuple[str, str]]:
    """Yield (path, text) for each string in a spec value."""
    if isinstance(value, dict):
        for key, item in value.items():
            yield from strings(item, f"{path}.{key}")
    elif isinstance(value, list):
        for index, item in enumerate(value):
            yield from strings(item, f"{path}[{index}]")
    elif isinstance(value, str):
        yield path, value


def arguments(values: dict, block: dict, path: str, rules: dict[str, dict]) -> set[str]:
    """Return each key of values that is not an argument of the schema block, or that a rule stops."""
    bad = set()
    for key, value in values.items():
        here = f"{path}.{key}"
        attribute = block.get("attributes", {}).get(key)
        nested = block.get("block_types", {}).get(key)
        # The rules come in order: secret before aws-sets.
        if attribute and attribute.get("sensitive") and not attribute.get("write_only"):
            bad.add(broken(here, rules["secret"]))
        elif attribute and attribute.get("computed") and not attribute.get("optional"):
            bad.add(broken(here, rules["aws-sets"]))
        elif nested:
            # A block is a list of maps in the spec.
            for index, item in enumerate(value if isinstance(value, list) else [value]):
                if isinstance(item, dict):
                    bad |= arguments(item, nested["block"], f"{here}[{index}]", rules)
        elif not attribute:
            bad.add(f"{here}: not an argument in the provider schema")
    return bad


def check_spec(spec: dict, schema: dict, rules: dict[str, dict]) -> set[str]:
    """Return each difference of the spec from the rulebook and the provider schema."""
    bad = {broken(f"open: {entry}", rules["no-rule"]) for entry in spec.get("open", [])}
    inputs = spec.get("inputs", {})
    for name, rule in inputs.items():
        if rule not in rules:
            bad.add(f"inputs.{name}: {rule} is not a rule id in {RULES}")

    blocks = {kind: s["block"] for p in schema["provider_schemas"].values() for kind, s in p.get("resource_schemas", {}).items()}
    resources = spec["resources"]
    for address, values in resources.items():
        kind = address.split(".")[0]
        if kind not in blocks:
            bad.add(f"{address}: {kind} is not a resource type in the provider schema")
            continue
        # lifecycle comes from the .tf files, not from the schema.
        values = {key: value for key, value in values.items() if key != "lifecycle"}
        bad |= arguments(values, blocks[kind], address, rules)
        for path, text in strings(values, address):
            for reference in REFERENCE.findall(text):
                match = ADDRESS.fullmatch(reference)
                if reference.startswith("data."):
                    bad.add(broken(path, rules["other-component"]))
                elif reference.startswith("var."):
                    if reference.split(".")[1] not in inputs:
                        bad.add(f"{path}: ${{{reference}}} has no rule in inputs")
                elif not match or match[1] not in resources:
                    bad.add(f"{path}: ${{{reference}}} names no resource of the spec")
    return bad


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
        value = value.get(key) if isinstance(value, dict) else None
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
    # A part of a string becomes text.
    whole = REFERENCE.fullmatch(want)
    if whole:
        value = lookup(whole[1], config, plan)
        return want if value is None else value
    return REFERENCE.sub(lambda m: m[0] if (value := lookup(m[1], config, plan)) is None else str(value), want)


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
    # Step 1: read the spec.
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    spec_file, schema_file = sys.argv[1:3]
    with open(spec_file) as file:
        spec = yaml.safe_load(file)

    # Step 2: check the shape of the spec. A typo in a key must fail.
    if not isinstance(spec, dict):
        sys.exit(f"{spec_file}: the spec must be a map")
    for key in spec:
        if key not in ("resources", "terraform", "inputs", "open"):
            sys.exit(f"{spec_file}: unknown key {key}. The spec has resources, and optional terraform, inputs and open")
    if not isinstance(spec.get("resources"), dict):
        sys.exit(f"{spec_file}: resources must be a map of address to values")
    for key, kind in (("terraform", dict), ("inputs", dict), ("open", list)):
        if not isinstance(spec.get(key, kind()), kind):
            sys.exit(f"{spec_file}: {key} must be a {'map' if kind is dict else 'list'}")

    # Step 3: the spec mode. Compare the spec with the rulebook and the provider schema.
    rules = {rule["id"]: rule for rule in yaml.safe_load(RULES.read_text())}
    with open(schema_file) as file:
        bad = check_spec(spec, json.load(file), rules)

    # Step 4: the full mode. Also compare the plans and the .tf files with the spec.
    if len(sys.argv) == 4:
        with open(sys.argv[3]) as file:
            config = yaml.safe_load(file) or {}
        bad |= check_plans(spec, Path(spec_file).parent, config, sys.stdin)

    # Step 5: print each difference, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
