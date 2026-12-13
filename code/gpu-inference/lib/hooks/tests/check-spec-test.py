#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-spec.py with sample plans and specs. prek runs it when the check or this test changes."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).parent.parent / "check-spec.py"

POLICY = {"Statement": [{"Effect": "Deny", "Condition": {"Bool": {"aws:SecureTransport": "false"}}}]}
SPEC = {
    "resources": {
        "aws_s3_bucket.state": {},
        "aws_s3_bucket_versioning.state": {"versioning_configuration": [{"status": "Enabled"}]},
        "aws_s3_bucket_policy.state": {"policy": POLICY},
        "aws_s3_bucket_public_access_block.state": {"block_public_acls": True},
    }
}


def resource(address: str, after: dict | None, mode: str = "managed") -> dict:
    """Return one resource_change of a plan."""
    return {"address": address, "mode": mode, "change": {"after": after}}


def good() -> list[dict]:
    """Return the resources of a plan that matches SPEC, with extra keys that the spec does not name."""
    return [
        resource("aws_s3_bucket.state", {"bucket": "b", "arn": "x"}),
        resource("aws_s3_bucket_versioning.state", {"bucket": "b", "versioning_configuration": [{"status": "Enabled", "mfa": None}]}),
        resource("aws_s3_bucket_policy.state", {"policy": json.dumps({"Version": "2012-10-17", **POLICY})}),
        resource("aws_s3_bucket_public_access_block.state", {"block_public_acls": True}),
    ]


def changed(address: str, after: dict | None) -> list[dict]:
    """Return the good plan with new values for one resource."""
    return [resource(address, after) if r["address"] == address else r for r in good()]


def run(*plans: list[dict]) -> str:
    """Run check-spec.py on SPEC and these plans, one test_plan message each. Return pass or fail."""
    return output(*plans)[0]


def output(*plans: list[dict]) -> tuple[str, str]:
    """Run check-spec.py on SPEC and these plans. Return pass or fail, and stderr."""
    lines = [json.dumps({"type": "test_plan", "test_plan": {"resource_changes": plan}}) for plan in plans]
    # A test result message has no plan. The check must skip it.
    lines.append(json.dumps({"type": "test_run", "test_run": {"status": "pass"}}))
    with tempfile.NamedTemporaryFile("w", suffix=".yaml", delete=False) as spec:
        json.dump(SPEC, spec)
    result = subprocess.run(
        [str(script), "account", spec.name],
        input="\n".join(lines),
        capture_output=True,
        text=True,
        check=False,
    )
    Path(spec.name).unlink()
    return ("pass" if result.returncode == 0 else "fail"), result.stderr


def main() -> None:
    plan = good()
    versioning, policy = "aws_s3_bucket_versioning.state", "aws_s3_bucket_policy.state"
    # One row for each case: (expected result, case, plans).
    cases = [
        ("pass", "the plan matches the spec", [plan]),
        ("pass", "a data source is not in the spec", [[*plan, resource("data.aws_region.x", {"name": "r"}, "data")]]),
        ("pass", "the resources are in two plans", [plan[:2], plan[2:]]),
        ("fail", "a value differs", [changed(versioning, {"versioning_configuration": [{"status": "Suspended"}]})]),
        ("fail", "a key of the spec is missing", [changed(versioning, {})]),
        ("fail", "a list is shorter than in the spec", [changed(versioning, {"versioning_configuration": []})]),
        ("fail", "the policy allows", [changed(policy, {"policy": json.dumps({"Statement": [{"Effect": "Allow"}]})})]),
        ("fail", "the policy is not JSON", [changed(policy, {"policy": "x"})]),
        ("fail", "a planned delete has no values after", [changed(versioning, None)]),
        ("fail", "a boolean is not a number", [changed("aws_s3_bucket_public_access_block.state", {"block_public_acls": 1})]),
        ("fail", "a resource is not in the spec", [[*plan, resource("aws_s3_bucket_acl.state", {"acl": "public-read"})]]),
        ("fail", "a resource of the spec is in no plan", [plan[:3]]),
    ]
    failed = [f"{case}: want {want}" for want, case, plans in cases if run(*plans) != want]

    # The message names the path, the wanted value and the planned value, so the agent can fix the code.
    _, err = output(changed(versioning, {"versioning_configuration": [{"status": "Suspended"}]}))
    if 'versioning_configuration[0].status: want "Enabled", planned "Suspended"' not in err:
        failed.append(f"message of a value that differs: {err.strip()}")

    # Print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
