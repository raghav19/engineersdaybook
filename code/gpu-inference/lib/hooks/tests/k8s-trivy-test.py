#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Tests k8s-trivy.sh with the fixture manifests in k8s-trivy/. prek runs it when the hook or this test changes."""

import os
import subprocess
import sys
from pathlib import Path

tests = Path(__file__).parent
script = tests.parent / "k8s-trivy.sh"
# The hook runs from the repo root, as prek runs it.
repo = tests.parents[4]
fixtures = (tests / "k8s-trivy").relative_to(repo)

# One row for each case: (expected result, case folder, ignore file of the case).
# None uses the .trivyignore of the project.
CASES = [
    ("fail", "privileged-pod", None),
    ("pass", "good-deployment", None),
    # The patch alone is not a full Deployment. Only the rendered output passes.
    ("pass", "good-overlay", None),
    # The project .trivyignore does not have this check, so the same case must fail.
    ("fail", "ignored-check", None),
    ("pass", "ignored-check", "ignored-check/.trivyignore"),
]


def run(case: str, ignorefile: str | None) -> str:
    """Run k8s-trivy.sh on one case folder. Return pass or fail."""
    env = os.environ.copy()
    env.pop("TRIVY_IGNOREFILE", None)
    if ignorefile:
        env["TRIVY_IGNOREFILE"] = str(fixtures / ignorefile)
    result = subprocess.run(
        [str(script), str(fixtures / case)],
        cwd=repo,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode not in (0, 1):
        print(result.stdout, result.stderr, file=sys.stderr)
    return "pass" if result.returncode == 0 else "fail"


def main() -> None:
    failed = []

    # Each case must give the expected result.
    for want, case, ignorefile in CASES:
        if run(case, ignorefile) != want:
            failed.append(f"{case} (ignore file {ignorefile}): want {want}")

    # Print each failed case, then exit 1 so that prek stops.
    for item in failed:
        print(f"FAIL: {item}", file=sys.stderr)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
