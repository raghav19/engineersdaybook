#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["pyyaml==6.0.3"]
# ///
"""check-spec/terraform-schema: compare a Terraform spec with the rulebook and the provider schema.

usage: terraform-schema.py <spec.yaml> <schema.json>
  schema.json: the output of terraform providers schema -json.
Test: ../tests/check-spec-terraform-schema-test.py
It needs no .tf file, so it runs before the code exists. terraform-plan.py compares the plans later.

The spec sits in the folder of the component. The owner approves it, and the agent does not change it.
  resources: the end state, as {address: values}. Each key is an argument of the registry page of the resource.
             A resource can also have lifecycle, for example {prevent_destroy: true}. It comes from the .tf files.
             A value can be ${var.<name>} for a config value, or ${<address>.<attribute>} for a reference.
  terraform: optional. The terraform block of the .tf files, for example {backend: {s3: {use_lockfile: true}}}.
  inputs:    optional. The rule of each config value, as {<name>: <rule id>}. The rules are in terraform-rules.yaml.
  open:      optional. The values that only the owner can give. The check fails while the list has an entry.

The check:
  - The spec has only the keys above, each with its type.
  - Each key of a resource is an argument of the provider schema. The rules secret and aws-sets stop a key.
  - Each ${var.<name>} has its rule in inputs. Each ${<address>.<attribute>} names a resource of the spec.
  - Each rule id in inputs is in the rulebook. Each entry in open fails.
Prints each error with its path, and exits 1.
"""

import json
import re
import sys
from collections.abc import Iterator
from pathlib import Path

import yaml  # ty: ignore[import-not-found]  # a PEP 723 dependency: ty in prek sees only the image Python

RULES = Path(__file__).parent / "terraform-rules.yaml"
# ${...} in a spec value, and an address with an optional index, then the attribute.
REFERENCE = re.compile(r"\$\{([^}]+)\}")
ADDRESS = re.compile(r"([a-z0-9_]+\.[A-Za-z0-9_-]+(?:\[[^\]]+\])?)\.(.+)")


def load(spec_file: str) -> dict:
    """Return the spec. Exit when its shape is wrong: a typo in a key must fail."""
    with open(spec_file) as file:
        spec = yaml.safe_load(file)
    if not isinstance(spec, dict):
        sys.exit(f"{spec_file}: the spec must be a map")
    for key in spec:
        if key not in ("resources", "terraform", "inputs", "open"):
            sys.exit(f"{spec_file}: unknown key {key}. The spec has resources, and optional terraform, inputs and open")
    if not isinstance(spec.get("resources"), dict):
        sys.exit(f"{spec_file}: resources must be a map of address to values")
    if not isinstance(spec.get("terraform", {}), dict):
        sys.exit(f"{spec_file}: terraform must be a map")
    if not isinstance(spec.get("inputs", {}), dict):
        sys.exit(f"{spec_file}: inputs must be a map")
    if not isinstance(spec.get("open", []), list):
        sys.exit(f"{spec_file}: open must be a list")
    return spec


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
            # A block is a list of maps in the spec. One map alone also works.
            items = value
            if not isinstance(value, list):
                items = [value]
            for index, item in enumerate(items):
                if isinstance(item, dict):
                    bad |= arguments(item, nested["block"], f"{here}[{index}]", rules)
        elif not attribute:
            bad.add(f"{here}: not an argument in the provider schema")
    return bad


def references(values: dict, path: str, spec: dict, rules: dict[str, dict]) -> set[str]:
    """Return each ${...} in values that has no rule in inputs, or that names no resource of the spec."""
    bad = set()
    for here, text in strings(values, path):
        for reference in REFERENCE.findall(text):
            if reference.startswith("data."):
                bad.add(broken(here, rules["other-component"]))
            elif reference.startswith("var."):
                name = reference.split(".")[1]
                if name not in spec.get("inputs", {}):
                    bad.add(f"{here}: ${{{reference}}} has no rule in inputs")
            else:
                match = ADDRESS.fullmatch(reference)
                if not match or match[1] not in spec["resources"]:
                    bad.add(f"{here}: ${{{reference}}} names no resource of the spec")
    return bad


def check_spec(spec: dict, schema: dict, rules: dict[str, dict]) -> set[str]:
    """Return each difference of the spec from the rulebook and the provider schema."""
    bad = set()

    # Step 1: each entry in open waits for the owner.
    for entry in spec.get("open", []):
        bad.add(broken(f"open: {entry}", rules["no-rule"]))

    # Step 2: each input names a rule of the rulebook.
    for name, rule in spec.get("inputs", {}).items():
        if rule not in rules:
            bad.add(f"inputs.{name}: {rule} is not a rule id in {RULES}")

    # Step 3: get the schema block of each resource type. A spec with no provider pin has none.
    blocks = {}
    for provider in schema.get("provider_schemas", {}).values():
        for kind, resource_schema in provider.get("resource_schemas", {}).items():
            blocks[kind] = resource_schema["block"]

    # Step 4: compare each resource of the spec with its schema block.
    for address, values in spec["resources"].items():
        kind = address.split(".")[0]
        if kind not in blocks:
            bad.add(f"{address}: {kind} is not a resource type in the provider schema")
            continue
        # lifecycle comes from the .tf files, not from the schema.
        values = dict(values)
        values.pop("lifecycle", None)
        bad |= arguments(values, blocks[kind], address, rules)
        bad |= references(values, address, spec, rules)
    return bad


def main() -> None:
    # Step 1: read the spec, the rulebook and the schema.
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    spec_file, schema_file = sys.argv[1:]
    spec = load(spec_file)
    rules = {}
    for rule in yaml.safe_load(RULES.read_text()):
        rules[rule["id"]] = rule
    with open(schema_file) as file:
        schema = json.load(file)

    # Step 2: print each error, then exit 1 so that prek stops.
    bad = check_spec(spec, schema, rules)
    for item in sorted(bad):
        print(f"{spec_file}: {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
