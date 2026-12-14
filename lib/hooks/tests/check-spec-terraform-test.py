#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-spec/terraform.py with sample plans and sample specs. prek runs it when the check changes."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).parent.parent / "check-spec" / "terraform.py"
# One folder for each case of the keys that only the .tf files have: a spec.yaml and a main.tf.
FIXTURES = Path(__file__).parent / "check-spec-terraform"

POLICY = {"Statement": [{"Effect": "Deny", "Condition": {"Bool": {"aws:SecureTransport": "false"}}}]}
SPEC = {
    "resources": {
        "aws_s3_bucket.state": {},
        "aws_s3_bucket_versioning.state": {"versioning_configuration": [{"status": "Enabled"}]},
        "aws_s3_bucket_policy.state": {"policy": POLICY},
        "aws_s3_bucket_public_access_block.state": {"block_public_acls": True},
    },
}
VERSIONING, POLICY_ADDRESS = "aws_s3_bucket_versioning.state", "aws_s3_bucket_policy.state"

# A part of the output of terraform providers schema -json: the flags that the rules read.
SCHEMA = {
    "provider_schemas": {
        "registry.terraform.io/hashicorp/aws": {
            "resource_schemas": {
                "aws_s3_bucket": {"block": {"attributes": {"bucket": {"optional": True, "computed": True}, "arn": {"computed": True}}}},
                "aws_s3_bucket_versioning": {
                    "block": {
                        "attributes": {"bucket": {"required": True}},
                        "block_types": {"versioning_configuration": {"block": {"attributes": {"status": {"required": True}}}}},
                    }
                },
                "aws_s3_bucket_policy": {"block": {"attributes": {"bucket": {"required": True}, "policy": {"required": True}}}},
                "aws_s3_bucket_public_access_block": {"block": {"attributes": {"block_public_acls": {"optional": True}}}},
                "aws_db_instance": {
                    "block": {
                        "attributes": {
                            "password": {"optional": True, "sensitive": True},
                            "password_wo": {"optional": True, "sensitive": True, "write_only": True},
                        }
                    }
                },
            }
        }
    }
}
# The config values, as config-builder writes them.
VALUES = {"state_bucket": "b", "tags": {"Project": "p"}}
# Specs with ${...} values, one for each of the rules shared, name and reference.
SHARED = {"state_bucket": "shared"}
NAME = {
    **SPEC,
    "resources": {**SPEC["resources"], "aws_s3_bucket.state": {"bucket": "${var.tags.Project}-b"}},
    "inputs": {"tags": "all-components"},
}
REFERENCE = {**SPEC, "resources": {**SPEC["resources"], VERSIONING: {"bucket": "${aws_s3_bucket.state.bucket}"}}}


def resource(address: str, after: dict | None, mode: str = "managed") -> dict:
    """Return one resource of a plan."""
    return {"address": address, "mode": mode, "change": {"after": after}}


def good() -> list[dict]:
    """Return a plan that matches SPEC. It has extra keys that the spec does not name."""
    return [
        resource("aws_s3_bucket.state", {"bucket": "b", "arn": "x"}),
        resource(VERSIONING, {"bucket": "b", "versioning_configuration": [{"status": "Enabled", "mfa": None}]}),
        resource(POLICY_ADDRESS, {"policy": json.dumps({"Version": "2012-10-17", **POLICY})}),
        resource("aws_s3_bucket_public_access_block.state", {"block_public_acls": True}),
    ]


def changed(address: str, after: dict | None) -> list[dict]:
    """Return the good plan with new values for one resource."""
    return [resource(address, after) if r["address"] == address else r for r in good()]


def run(spec_file: Path, plans: tuple[list[dict], ...] | None) -> tuple[str, str]:
    """Run check-spec/terraform.py on a spec file and the plans. Return pass or fail, and the message.

    With no plans, run the spec mode. With plans, run the full mode.
    """
    with tempfile.TemporaryDirectory() as folder:
        schema_file, values_file = Path(folder) / "schema.json", Path(folder) / "values.yaml"
        schema_file.write_text(json.dumps(SCHEMA))
        values_file.write_text(json.dumps(VALUES))
        command, lines = [str(script), str(spec_file), str(schema_file)], []
        if plans is not None:
            command.append(str(values_file))
            # Write each plan as one test_plan line, as terraform test prints it.
            lines = [json.dumps({"type": "test_plan", "test_plan": {"resource_changes": plan}}) for plan in plans]
            # A test result line has no plan. The check must skip it.
            lines.append(json.dumps({"type": "test_run", "test_run": {"status": "pass"}}))
        result = subprocess.run(command, input="\n".join(lines), capture_output=True, text=True, check=False)
    return ("pass" if result.returncode == 0 else "fail"), result.stderr


def check(*plans: list[dict], spec: dict = SPEC) -> tuple[str, str]:
    """Run the full mode on a spec from this file, in an empty folder with no .tf file."""
    # JSON is also valid YAML. The folder goes away after the run.
    with tempfile.TemporaryDirectory() as folder:
        spec_file = Path(folder) / "spec.yaml"
        spec_file.write_text(json.dumps(spec))
        return run(spec_file, plans)


def check_spec(spec: dict) -> tuple[str, str]:
    """Run the spec mode on a spec from this file. The spec mode reads no plan."""
    with tempfile.TemporaryDirectory() as folder:
        spec_file = Path(folder) / "spec.yaml"
        spec_file.write_text(json.dumps(spec))
        return run(spec_file, None)


def with_resource(address: str, values: dict, **keys: object) -> dict:
    """Return SPEC with one more resource, or new values for one resource, and other top-level keys."""
    return {**SPEC, "resources": {**SPEC["resources"], address: values}, **keys}


def check_fixture(case: str, *plans: list[dict]) -> tuple[str, str]:
    """Run the check on the spec.yaml and main.tf of one folder in FIXTURES."""
    return run(FIXTURES / case / "spec.yaml", plans)


def main() -> None:
    plan = good()

    # Step 1: one row for each case: (expected result, case, plans, spec).
    cases = [
        ("pass", "the plan matches the spec", [plan], SPEC),
        ("pass", "a data source is not in the spec", [[*plan, resource("data.aws_region.x", {"name": "r"}, "data")]], SPEC),
        ("pass", "the resources are in two plans", [plan[:2], plan[2:]], SPEC),
        ("fail", "a value differs", [changed(VERSIONING, {"versioning_configuration": [{"status": "Suspended"}]})], SPEC),
        ("fail", "a key of the spec is missing", [changed(VERSIONING, {})], SPEC),
        ("fail", "a list is shorter than in the spec", [changed(VERSIONING, {"versioning_configuration": []})], SPEC),
        ("fail", "the policy allows", [changed(POLICY_ADDRESS, {"policy": json.dumps({"Statement": [{"Effect": "Allow"}]})})], SPEC),
        ("fail", "the policy is not JSON", [changed(POLICY_ADDRESS, {"policy": "x"})], SPEC),
        ("fail", "a planned delete has no values after", [changed(VERSIONING, None)], SPEC),
        ("fail", "a boolean is not a number", [changed("aws_s3_bucket_public_access_block.state", {"block_public_acls": 1})], SPEC),
        ("fail", "a resource is not in the spec", [[*plan, resource("aws_s3_bucket_acl.state", {"acl": "public-read"})]], SPEC),
        ("fail", "a resource of the spec is in no plan", [plan[:3]], SPEC),
        ("fail", "the spec has a key other than resources", [plan], {**SPEC, "adapter": "terraform"}),
        ("fail", "the spec has no resources", [plan], {}),
        ("fail", "resources is not a map", [plan], {**SPEC, "resources": []}),
        # The ${...} values: a config value from config-builder, or a value of the same plan.
        (
            "pass",
            "a whole value from the config",
            [plan],
            with_resource("aws_s3_bucket.state", {"bucket": "${var.state_bucket}"}, inputs=SHARED),
        ),
        ("pass", "a name from the config", [changed("aws_s3_bucket.state", {"bucket": "p-b"})], NAME),
        ("fail", "a name differs from the config", [plan], NAME),
        ("pass", "a reference in the same plan", [plan], REFERENCE),
        ("fail", "a reference differs", [changed(VERSIONING, {"bucket": "c"})], REFERENCE),
        ("fail", "a reference is not known", [plan], with_resource(VERSIONING, {"bucket": "${aws_s3_bucket.state.id}"})),
        ("fail", "the full mode also checks the spec", [plan], {**SPEC, "open": ["x"]}),
    ]

    # Step 2: run each case, and keep the cases with a wrong result.
    failed = [f"{case}: want {want}" for want, case, plans, spec in cases if check(*plans, spec=spec)[0] != want]

    # Step 2a: the spec mode reads no plan. One row for each case: (result, case, spec).
    spec_cases = [
        ("pass", "the spec matches the schema", SPEC),
        ("pass", "open is empty", {**SPEC, "open": []}),
        ("fail", "open has an entry", {**SPEC, "open": ["the size of the disk"]}),
        ("fail", "open is not a list", {**SPEC, "open": "x"}),
        ("pass", "an input has a rule", with_resource("aws_s3_bucket.state", {"bucket": "${var.state_bucket}"}, inputs=SHARED)),
        ("fail", "an input has an unknown rule", {**SPEC, "inputs": {"state_bucket": "fixed"}}),
        ("fail", "inputs is not a map", {**SPEC, "inputs": []}),
        ("fail", "a config value has no input", with_resource("aws_s3_bucket.state", {"bucket": "${var.state_bucket}"})),
        ("fail", "a value from another component", with_resource("aws_s3_bucket.state", {"bucket": "${data.aws_s3_bucket.x.bucket}"})),
        ("pass", "a reference to a resource of the spec", REFERENCE),
        ("fail", "a reference to a resource not in the spec", with_resource(VERSIONING, {"bucket": "${aws_s3_bucket.x.bucket}"})),
        ("fail", "a key is not an argument", with_resource("aws_s3_bucket.state", {"buckets": "b"})),
        ("fail", "a key that AWS sets", with_resource("aws_s3_bucket.state", {"arn": "x"})),
        ("pass", "a key that AWS sets when the spec does not", with_resource("aws_s3_bucket.state", {"bucket": "b"})),
        ("fail", "a secret", with_resource("aws_db_instance.x", {"password": "x"})),
        ("pass", "a write-only secret", with_resource("aws_db_instance.x", {"password_wo": "x"})),
        ("fail", "a resource type is not in the schema", with_resource("aws_s3_buckets.x", {})),
        ("fail", "a key of a block is not an argument", with_resource(VERSIONING, {"versioning_configuration": [{"state": "Enabled"}]})),
        ("pass", "lifecycle is not in the schema", with_resource("aws_s3_bucket.state", {"lifecycle": {"prevent_destroy": True}})),
    ]
    failed += [f"spec mode, {case}: want {want}" for want, case, spec in spec_cases if check_spec(spec)[0] != want]

    # Step 3: the keys that only the .tf files have. One row for each case: (expected result, case, plans, spec, tf).
    # The folder name is the case. Each fixture plans one bucket.
    bucket = [resource("aws_s3_bucket.state", {"bucket": "b"})]
    indexed = [resource('aws_s3_bucket.state["a"]', {"bucket": "b"})]
    source_cases = [
        ("pass", "prevent-destroy-true", bucket),
        ("fail", "prevent-destroy-false", bucket),
        ("fail", "no-lifecycle-block", bucket),
        ("fail", "no-resource-block", bucket),
        ("pass", "address-with-index", indexed),
        ("pass", "use-lockfile-true", bucket),
        ("fail", "use-lockfile-false", bucket),
        ("fail", "no-backend", bucket),
        ("fail", "terraform-not-a-map", bucket),
    ]
    for want, case, plan_of_case in source_cases:
        if check_fixture(case, plan_of_case)[0] != want:
            failed.append(f"{case}: want {want}")

    # Step 4: the message must name the path and both values.
    _, message = check(changed(VERSIONING, {"versioning_configuration": [{"status": "Suspended"}]}))
    if 'versioning_configuration[0].status: want "Enabled", got "Suspended"' not in message:
        failed.append(f"message of a value that differs: {message.strip()}")
    _, message = check_fixture("prevent-destroy-false", bucket)
    if "aws_s3_bucket.state.lifecycle.prevent_destroy: want true, got false" not in message:
        failed.append(f"message of a lifecycle value: {message.strip()}")

    # Step 4a: the message of a rule names its id, its ask and its place.
    _, message = check_spec({**SPEC, "open": ["the size of the disk"]})
    if "open: the size of the disk: rule no-rule: All other values. Only the owner knows the value. Place: none" not in message:
        failed.append(f"message of an open entry: {message.strip()}")
    _, message = check_spec(with_resource("aws_s3_bucket.state", {"arn": "x"}))
    if "aws_s3_bucket.state.arn: rule aws-sets: Does AWS set it" not in message:
        failed.append(f"message of a key that AWS sets: {message.strip()}")

    # Step 5: print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
