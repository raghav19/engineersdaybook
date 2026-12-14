#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-spec/terraform-schema.py with sample specs and a sample schema. prek runs it when the check changes."""

import copy
import json
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).parent.parent / "check-spec" / "terraform-schema.py"

SPEC = {
    "resources": {
        "aws_s3_bucket.state": {},
        "aws_s3_bucket_versioning.state": {"versioning_configuration": [{"status": "Enabled"}]},
    },
}
VERSIONING = "aws_s3_bucket_versioning.state"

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


def with_keys(**keys: object) -> dict:
    """Return a copy of SPEC with new top-level keys."""
    spec: dict = copy.deepcopy(SPEC)
    spec.update(keys)
    return spec


def with_resource(address: str, values: dict, **keys: object) -> dict:
    """Return a copy of SPEC with one more resource, or new values for one resource, and new top-level keys."""
    spec = with_keys(**keys)
    spec["resources"][address] = values
    return spec


def check(spec: dict) -> tuple[str, str]:
    """Run the check on a spec. Return pass or fail, and the message."""
    # JSON is also valid YAML. The folder goes away after the run.
    with tempfile.TemporaryDirectory() as folder:
        spec_file, schema_file = Path(folder) / "spec.yaml", Path(folder) / "schema.json"
        spec_file.write_text(json.dumps(spec))
        schema_file.write_text(json.dumps(SCHEMA))
        result = subprocess.run([str(script), str(spec_file), str(schema_file)], capture_output=True, text=True, check=False)
    if result.returncode == 0:
        return "pass", result.stderr
    return "fail", result.stderr


def main() -> None:
    config_value = {"bucket": "${var.state_bucket}"}
    shared = {"state_bucket": "shared"}

    # Step 1: one row for each case: (expected result, case, spec).
    cases = [
        # The shape of the spec.
        ("pass", "the spec matches the schema", SPEC),
        ("fail", "the spec has a key other than resources", with_keys(adapter="terraform")),
        ("fail", "the spec has no resources", {}),
        ("fail", "resources is not a map", with_keys(resources=[])),
        ("fail", "terraform is not a map", with_keys(terraform=[])),
        # open and inputs.
        ("pass", "open is empty", with_keys(open=[])),
        ("fail", "open has an entry", with_keys(open=["the size of the disk"])),
        ("fail", "open is not a list", with_keys(open="x")),
        ("pass", "an input has a rule", with_resource("aws_s3_bucket.state", config_value, inputs=shared)),
        ("fail", "an input has an unknown rule", with_keys(inputs={"state_bucket": "fixed"})),
        ("fail", "inputs is not a map", with_keys(inputs=[])),
        # The ${...} values.
        ("fail", "a config value has no input", with_resource("aws_s3_bucket.state", config_value)),
        ("fail", "a value from another component", with_resource("aws_s3_bucket.state", {"bucket": "${data.aws_s3_bucket.x.bucket}"})),
        ("pass", "a reference to a resource of the spec", with_resource(VERSIONING, {"bucket": "${aws_s3_bucket.state.bucket}"})),
        ("fail", "a reference to a resource not in the spec", with_resource(VERSIONING, {"bucket": "${aws_s3_bucket.x.bucket}"})),
        # The keys against the provider schema.
        ("fail", "a key is not an argument", with_resource("aws_s3_bucket.state", {"buckets": "b"})),
        ("fail", "a key that AWS sets", with_resource("aws_s3_bucket.state", {"arn": "x"})),
        ("pass", "a key that AWS sets when the spec does not", with_resource("aws_s3_bucket.state", {"bucket": "b"})),
        ("fail", "a secret", with_resource("aws_db_instance.x", {"password": "x"})),
        ("pass", "a write-only secret", with_resource("aws_db_instance.x", {"password_wo": "x"})),
        ("fail", "a resource type is not in the schema", with_resource("aws_s3_buckets.x", {})),
        ("fail", "a key of a block is not an argument", with_resource(VERSIONING, {"versioning_configuration": [{"state": "Enabled"}]})),
        ("pass", "lifecycle is not in the schema", with_resource("aws_s3_bucket.state", {"lifecycle": {"prevent_destroy": True}})),
    ]

    # Step 2: run each case, and keep the cases with a wrong result.
    failed = []
    for want, case, spec in cases:
        if check(spec)[0] != want:
            failed.append(f"{case}: want {want}")

    # Step 3: the message of a rule names its id, its ask and its place.
    _, message = check(with_keys(open=["the size of the disk"]))
    if "open: the size of the disk: rule no-rule: All other values. Only the owner knows the value. Place: none" not in message:
        failed.append(f"message of an open entry: {message.strip()}")
    _, message = check(with_resource("aws_s3_bucket.state", {"arn": "x"}))
    if "aws_s3_bucket.state.arn: rule aws-sets: Does AWS set it" not in message:
        failed.append(f"message of a key that AWS sets: {message.strip()}")

    # Step 4: print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
