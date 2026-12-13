#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""check-names: check each AWS name in the plans of `terraform test` (ADR 0017).

usage: terraform test -json -verbose | check-names.py <component> <project> [<region code>]
       check-names.py --selftest

Reads the plan of each `run` from stdin. A plan of a mock test has the real names, with no AWS call.
Checks the `name`, `bucket` and `tags.Name` of each managed resource:
  - account has global names: <project>-<what>
  - the other components have regional names: <project>-<region code>-<what>
  - a name has the region code only once: az1, not use1-az1
Prints each wrong name and exits 1.
"""

import json
import sys


def names(plan: dict) -> list[tuple[str, str]]:
    """Return (resource address, name) for each name in one plan."""
    found = []
    # Each resource_change is one resource of the plan, with its values after the change.
    for change in plan.get("resource_changes", []):
        after = change["change"].get("after")
        # Skip data sources: AWS owns their names. Skip a delete: it has no values after.
        if change["mode"] != "managed" or not after:
            continue
        # The three places of an AWS name. Most resources have only one of them.
        for value in (after.get("name"), after.get("bucket"), (after.get("tags") or {}).get("Name")):
            # Keep only names that the plan knows. An unknown value is not in the plan.
            if isinstance(value, str):
                found.append((change["address"], value))
    return found


def wrong(name: str, prefix: str, region_code: str) -> bool:
    """Return True when the name does not follow ADR 0017."""
    # Rule 1: the name is the prefix, or the prefix and then - or /.
    # The / is for ECR repos and secrets, for example gpu-inference-use1/vllm.
    if name != prefix and not name.startswith((prefix + "-", prefix + "/")):
        return True
    # Rule 2: the rest of the name must not have the region code again.
    # This finds use1-az1. The name must have az1.
    return bool(region_code) and region_code in name[len(prefix) :]


def selftest() -> None:
    # (wrong?, prefix, region code, name)
    cases = [
        (False, "gpu-inference", "", "gpu-inference-tfstate"),
        (False, "gpu-inference", "", "gpu-inference-account-monthly"),
        (True, "gpu-inference", "", "tfstate"),
        (True, "gpu-inference", "", "gpu-inferencex-tfstate"),
        (False, "gpu-inference-use1", "use1", "gpu-inference-use1"),
        (False, "gpu-inference-use1", "use1", "gpu-inference-use1-weights"),
        (False, "gpu-inference-use1", "use1", "gpu-inference-use1-nat-az1"),
        (False, "gpu-inference-use1", "use1", "gpu-inference-use1/vllm"),
        (True, "gpu-inference-use1", "use1", "gpu-inference-weights"),
        (True, "gpu-inference-use1", "use1", "gpu-inference-us-east-1-weights"),
        (True, "gpu-inference-use1", "use1", "gpu-inference-use1-private-use1-az1"),
        (True, "gpu-inference-use1", "use1", "gpu-inference-use1x"),
    ]
    # Each case must give the expected result. A failed assert names the case.
    for want, prefix, region_code, name in cases:
        assert wrong(name, prefix, region_code) == want, f"{name}: want wrong={want}"
    plan = {
        "resource_changes": [
            {"address": "aws_vpc.main", "mode": "managed", "change": {"after": {"tags": {"Name": "vpc"}}}},
            {"address": "data.aws_region.x", "mode": "data", "change": {"after": {"name": "us-east-1"}}},
            {"address": "aws_s3_bucket.old", "mode": "managed", "change": {"after": None}},
        ]
    }
    # Only tags.Name counts: a data source and a deleted resource have no name to check.
    assert names(plan) == [("aws_vpc.main", "vpc")], names(plan)
    print("selftest: ok")


def main() -> None:
    # terraform-test.sh runs the selftest first, before it checks the components.
    if sys.argv[1:] == ["--selftest"]:
        selftest()
        return

    # Step 1: read the arguments from terraform-test.sh. The region code can be empty.
    component, project = sys.argv[1], sys.argv[2]
    region_code = sys.argv[3] if len(sys.argv) > 3 else ""

    # Step 2: select the prefix that each name of this component must start with.
    # account has global names: the prefix is the project only, and rule 2 is off.
    if component == "account":
        prefix, region_code = project, ""
    # Each other component has regional names: the prefix is the project and the region code.
    elif region_code:
        prefix = f"{project}-{region_code}"
    # terraform-test.sh reads region_code from config/. Stop if it is not there yet.
    # Without it, the regional names of this component cannot be checked.
    else:
        sys.exit(f"{component} has regional names, but config/regions/<region>/region.yaml has no region_code (ADR 0017).")

    # Step 3: read the output of terraform test, one JSON message on each line.
    # A set keeps each wrong name once. Many runs plan the same resource.
    bad = set()
    for line in sys.stdin:
        message = json.loads(line)
        # Only a test_plan message has a plan. Skip the test results and the other messages.
        if message.get("type") != "test_plan":
            continue
        # Get each name of this plan, with the address of its resource.
        for address, name in names(message["test_plan"]):
            # Keep the names that break rule 1 or rule 2 of wrong().
            if wrong(name, prefix, region_code):
                bad.add(f"{address}: {name}")

    # Step 4: print each wrong name, then exit 1 so that prek stops.
    for item in sorted(bad):
        print(f"{component}: wrong name, want {prefix}-<what> (ADR 0017): {item}", file=sys.stderr)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
