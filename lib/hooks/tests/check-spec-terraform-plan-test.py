#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-spec/terraform-plan.py with sample plans and sample specs. prek runs it when the check changes."""

import copy
import json
import subprocess
import sys
import tempfile
from pathlib import Path

script = Path(__file__).parent.parent / "check-spec" / "terraform-plan.py"
# One folder for each case of the keys that only the .tf files have: a spec.yaml and a main.tf.
FIXTURES = Path(__file__).parent / "check-spec-terraform-plan"

POLICY = {"Statement": [{"Effect": "Deny", "Condition": {"Bool": {"aws:SecureTransport": "false"}}}]}
SPEC = {
    "resources": {
        "aws_s3_bucket.state": {},
        "aws_s3_bucket_versioning.state": {"versioning_configuration": [{"status": "Enabled"}]},
        "aws_s3_bucket_policy.state": {"policy": POLICY},
        "aws_s3_bucket_public_access_block.state": {"block_public_acls": True},
    },
}
BUCKET, VERSIONING, POLICY_ADDRESS = "aws_s3_bucket.state", "aws_s3_bucket_versioning.state", "aws_s3_bucket_policy.state"
# The config values, as config-builder writes them.
VALUES = {"state_bucket": "b", "tags": {"Project": "p"}}


def with_resource(address: str, values: dict, **keys: object) -> dict:
    """Return a copy of SPEC with new values for one resource, and new top-level keys."""
    spec: dict = copy.deepcopy(SPEC)
    spec["resources"][address] = values
    spec.update(keys)
    return spec


def resource(address: str, after: dict | None, mode: str = "managed") -> dict:
    """Return one resource of a plan."""
    return {"address": address, "mode": mode, "change": {"after": after}}


def good() -> list[dict]:
    """Return a plan that matches SPEC. It has extra keys that the spec does not name."""
    policy = {"Version": "2012-10-17", "Statement": POLICY["Statement"]}
    return [
        resource(BUCKET, {"bucket": "b", "arn": "x"}),
        resource(VERSIONING, {"bucket": "b", "versioning_configuration": [{"status": "Enabled", "mfa": None}]}),
        resource(POLICY_ADDRESS, {"policy": json.dumps(policy)}),
        resource("aws_s3_bucket_public_access_block.state", {"block_public_acls": True}),
    ]


def changed(address: str, after: dict | None) -> list[dict]:
    """Return the good plan with new values for one resource."""
    plan = []
    for item in good():
        if item["address"] == address:
            item = resource(address, after)
        plan.append(item)
    return plan


def run(spec_file: Path, plans: tuple[list[dict], ...]) -> tuple[str, str]:
    """Run the check on a spec file and the plans. Return pass or fail, and the message."""
    # Write each plan as one test_plan line, as terraform test prints it.
    lines = []
    for plan in plans:
        lines.append(json.dumps({"type": "test_plan", "test_plan": {"resource_changes": plan}}))
    # A test result line has no plan. The check must skip it.
    lines.append(json.dumps({"type": "test_run", "test_run": {"status": "pass"}}))
    with tempfile.TemporaryDirectory() as folder:
        values_file = Path(folder) / "values.yaml"
        values_file.write_text(json.dumps(VALUES))
        command = [str(script), str(spec_file), str(values_file)]
        result = subprocess.run(command, input="\n".join(lines), capture_output=True, text=True, check=False)
    if result.returncode == 0:
        return "pass", result.stderr
    return "fail", result.stderr


def check(*plans: list[dict], spec: dict = SPEC) -> tuple[str, str]:
    """Run the check on a spec from this file, in an empty folder with no .tf file."""
    # JSON is also valid YAML. The folder goes away after the run.
    with tempfile.TemporaryDirectory() as folder:
        spec_file = Path(folder) / "spec.yaml"
        spec_file.write_text(json.dumps(spec))
        return run(spec_file, plans)


def check_fixture(case: str, *plans: list[dict]) -> tuple[str, str]:
    """Run the check on the spec.yaml and main.tf of one folder in FIXTURES."""
    return run(FIXTURES / case / "spec.yaml", plans)


def main() -> None:
    plan = good()
    data_source = resource("data.aws_region.x", {"name": "r"}, "data")
    extra = resource("aws_s3_bucket_acl.state", {"acl": "public-read"})
    name = with_resource(BUCKET, {"bucket": "${var.tags.Project}-b"}, inputs={"tags": "all-components"})
    reference = with_resource(VERSIONING, {"bucket": "${aws_s3_bucket.state.bucket}"})

    # Step 1: one row for each case: (expected result, case, plans, spec).
    cases = [
        # The plans against the spec.
        ("pass", "the plan matches the spec", [plan], SPEC),
        ("pass", "a data source is not in the spec", [[*plan, data_source]], SPEC),
        ("pass", "the resources are in two plans", [plan[:2], plan[2:]], SPEC),
        ("fail", "a value differs", [changed(VERSIONING, {"versioning_configuration": [{"status": "Suspended"}]})], SPEC),
        ("fail", "a key of the spec is missing", [changed(VERSIONING, {})], SPEC),
        ("fail", "a list is shorter than in the spec", [changed(VERSIONING, {"versioning_configuration": []})], SPEC),
        ("fail", "the policy allows", [changed(POLICY_ADDRESS, {"policy": json.dumps({"Statement": [{"Effect": "Allow"}]})})], SPEC),
        ("fail", "the policy is not JSON", [changed(POLICY_ADDRESS, {"policy": "x"})], SPEC),
        ("fail", "a planned delete has no values after", [changed(VERSIONING, None)], SPEC),
        ("fail", "a boolean is not a number", [changed("aws_s3_bucket_public_access_block.state", {"block_public_acls": 1})], SPEC),
        ("fail", "a resource is not in the spec", [[*plan, extra]], SPEC),
        ("fail", "a resource of the spec is in no plan", [plan[:3]], SPEC),
        # The ${...} values: a config value from config-builder, or a value of the same plan.
        ("pass", "a whole value from the config", [plan], with_resource(BUCKET, {"bucket": "${var.state_bucket}"})),
        ("pass", "a name from the config", [changed(BUCKET, {"bucket": "p-b"})], name),
        ("fail", "a name differs from the config", [plan], name),
        ("pass", "a reference in the same plan", [plan], reference),
        ("fail", "a reference differs", [changed(VERSIONING, {"bucket": "c"})], reference),
        ("fail", "a reference is not known", [plan], with_resource(VERSIONING, {"bucket": "${aws_s3_bucket.state.id}"})),
    ]

    # Step 2: run each case, and keep the cases with a wrong result.
    failed = []
    for want, case, plans, spec in cases:
        if check(*plans, spec=spec)[0] != want:
            failed.append(f"{case}: want {want}")

    # Step 3: the keys that only the .tf files have. One row for each case: (expected result, case, plans).
    # The folder name is the case. Each fixture plans one bucket.
    bucket = [resource(BUCKET, {"bucket": "b"})]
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

    # Step 5: print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
