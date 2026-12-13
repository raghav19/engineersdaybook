"""The terraform adapter of check-spec.py.

It reads the output of `terraform test -json -verbose`, and gives check-spec.py
the address and the planned values of each resource that the code makes.
"""

import json
from collections.abc import Iterator
from typing import TextIO


def read(stream: TextIO) -> Iterator[tuple[str, dict | None]]:
    """Yield (address, planned values) for each managed resource. A planned delete has no values."""
    # Step 1: terraform test prints one JSON message on each line.
    for line in stream:
        message = json.loads(line)

        # Step 2: only a test_plan message has a plan. Skip the other messages.
        if message.get("type") != "test_plan":
            continue

        # Step 3: give each resource of the plan to check-spec.py.
        for change in message["test_plan"].get("resource_changes", []):
            # Skip data sources: they read AWS and make nothing.
            if change["mode"] == "managed":
                yield change["address"], change["change"].get("after")
