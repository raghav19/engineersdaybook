#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""Prints the Kustomization name and the Flux revision of a `flux push artifact`. flux-health.sh runs it."""

import json
import shlex
import sys


def main() -> None:
    hook_input = json.load(sys.stdin)

    # Step 1: the name and the tag from the URL, for example oci://ghcr.io/raghav19/gpu-inference/vllm:preview.
    words = shlex.split(hook_input["tool_input"]["command"])
    url = next((word for word in words if word.startswith("oci://")), "")
    name, _, tag = url.rpartition("/")[2].partition(":")

    # Step 2: the digest. flux prints <repository>@sha256:<64 hex> in its log and its JSON.
    response = hook_input.get("tool_response", {})
    output = response.get("stdout", "") + response.get("stderr", "") if isinstance(response, dict) else str(response)
    digest = output.partition("@sha256:")[2][:64]

    if not (name and tag and len(digest) == 64):
        print(f"flux-health: no name, tag or digest in the push. Push to oci://<repository>/<name>:<tag>. URL: {url!r}", file=sys.stderr)
        sys.exit(1)

    # Step 3: the revision format of an OCIRepository is <tag>@sha256:<digest>.
    # Docs: https://fluxcd.io/flux/components/source/ocirepositories/
    print(name, f"{tag}@sha256:{digest}")


if __name__ == "__main__":
    main()
