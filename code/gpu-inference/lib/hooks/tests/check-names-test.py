#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests check-names.py with sample plans. prek runs it when the check or this test changes."""

import json
import subprocess
import sys
from pathlib import Path

script = Path(__file__).parent.parent / "check-names.py"

# The prefixes of the dev account and the prod env, as terraform-test.sh gets them from accounts/.
PREFIXES = ["gpu-inference-dev", "gpu-inference-prod"]

# One row for each name: (expected result, name).
NAMES = [
    ("pass", "gpu-inference-dev-tfstate"),
    ("pass", "gpu-inference-dev-account-monthly"),
    ("pass", "gpu-inference-dev-use1"),
    ("pass", "gpu-inference-dev-use1-weights"),
    ("pass", "gpu-inference-dev-use1-nat-az1"),
    ("pass", "gpu-inference-dev-use1/vllm"),
    ("pass", "gpu-inference-prod-use1-weights"),
    ("fail", "tfstate"),
    ("fail", "gpu-inference-tfstate"),
    ("fail", "gpu-inferencex-dev-tfstate"),
    ("fail", "gpu-inference-devx-tfstate"),
    ("fail", "gpu-inference-preprod-use1-weights"),
    ("fail", "gpu-inference-us-east-1-weights"),
    ("fail", "gpu-inference-dev-use1-private-use1-az1"),
    ("fail", "gpu-inference-dev-use1/vllm-use1"),
]


def run(prefixes: list[str], *resources: dict) -> str:
    """Run check-names.py on one plan with these resources. Return pass or fail."""
    # The same JSON line that terraform test -json -verbose prints for one run.
    line = json.dumps({"type": "test_plan", "test_plan": {"resource_changes": list(resources)}})
    result = subprocess.run(
        [str(script), "storage/s3", *prefixes],
        input=line,
        capture_output=True,
        text=True,
        check=False,
    )
    return "pass" if result.returncode == 0 else "fail"


def bucket(name: str) -> dict:
    """Return a resource that has the name in its bucket field."""
    return {"address": "aws_s3_bucket.x", "mode": "managed", "change": {"after": {"bucket": name}}}


def main() -> None:
    failed = []

    # Step 1: each name of the table must give the expected result.
    for want, name in NAMES:
        if run(PREFIXES, bucket(name)) != want:
            failed.append(f"{name}: want {want}")

    # Step 2: the check also reads the Name tag. A bad tag must fail.
    tag = {"address": "aws_vpc.main", "mode": "managed", "change": {"after": {"tags": {"Name": "vpc"}}}}
    if run(PREFIXES, tag) != "fail":
        failed.append("tags.Name: want fail")

    # Step 3: skip a data source and a deleted resource.
    # AWS owns the name of a data source. A delete has no values after.
    data = {"address": "data.aws_region.x", "mode": "data", "change": {"after": {"name": "us-east-1"}}}
    deleted = {"address": "aws_s3_bucket.old", "mode": "managed", "change": {"after": None}}
    if run(PREFIXES, data, deleted) != "pass":
        failed.append("data source or delete: want pass")

    # Step 4: with no prefix, the check must stop.
    if run([], bucket("gpu-inference-dev-tfstate")) != "fail":
        failed.append("no prefix: want fail")

    # Print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
