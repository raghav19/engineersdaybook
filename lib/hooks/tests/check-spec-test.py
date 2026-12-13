#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-spec.py with the terraform adapter, sample plans and sample specs. prek runs it when the check changes."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).parent.parent / "check-spec.py"

POLICY = {"Statement": [{"Effect": "Deny", "Condition": {"Bool": {"aws:SecureTransport": "false"}}}]}
SPEC = {
    "adapter": "terraform",
    "resources": {
        "aws_s3_bucket.state": {},
        "aws_s3_bucket_versioning.state": {"versioning_configuration": [{"status": "Enabled"}]},
        "aws_s3_bucket_policy.state": {"policy": POLICY},
        "aws_s3_bucket_public_access_block.state": {"block_public_acls": True},
    },
}
VERSIONING, POLICY_ADDRESS = "aws_s3_bucket_versioning.state", "aws_s3_bucket_policy.state"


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


def check(*plans: list[dict], spec: dict = SPEC) -> tuple[str, str]:
    """Run check-spec.py on the spec and the plans. Return pass or fail, and the message."""
    # Step 1: write each plan as one test_plan line, as terraform test prints it.
    lines = [json.dumps({"type": "test_plan", "test_plan": {"resource_changes": plan}}) for plan in plans]
    # A test result line has no plan. The adapter must skip it.
    lines.append(json.dumps({"type": "test_run", "test_run": {"status": "pass"}}))

    # Step 2: write the spec to a file. JSON is also valid YAML.
    with tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False) as file:
        json.dump(spec, file)

    # Step 3: run the check, then delete the spec file.
    result = subprocess.run([str(script), file.name], input="\n".join(lines), capture_output=True, text=True, check=False)
    Path(file.name).unlink()
    return ("pass" if result.returncode == 0 else "fail"), result.stderr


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
        ("fail", "the spec has no adapter", [plan], {"resources": SPEC["resources"]}),
        ("fail", "the adapter has no file", [plan], {**SPEC, "adapter": "nothing"}),
        ("fail", "resources is not a map", [plan], {**SPEC, "resources": []}),
    ]

    # Step 2: run each case, and keep the cases with a wrong result.
    failed = [f"{case}: want {want}" for want, case, plans, spec in cases if check(*plans, spec=spec)[0] != want]

    # Step 3: the message must name the path and both values.
    _, message = check(changed(VERSIONING, {"versioning_configuration": [{"status": "Suspended"}]}))
    if 'versioning_configuration[0].status: want "Enabled", got "Suspended"' not in message:
        failed.append(f"message of a value that differs: {message.strip()}")

    # Step 4: print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
