#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = []
# ///

import json
import os
import subprocess
import sys
from pathlib import Path

# claude code starts the hook from managed-settings.json
# and passes the json into that pipe

# step 1: read incoming json and convert to a dict
session_details: dict = json.load(sys.stdin)


# step 2: get the default TMPDIR, if not set, use /tmp
folder: str = os.environ.get("TMPDIR", "/tmp")

# step 3: the round counter file, one line for each failed commit
session_id: str = session_details["session_id"]
file: str = f"commit-on-stop-{session_id}"

rounds = Path(folder) / file

# step 4: look for stop hook active flag
if not session_details["stop_hook_active"]:
    rounds.unlink(missing_ok=True)

# added: go to the folder where Claude worked, so that git acts on it
try:
    os.chdir(session_details["cwd"])
except OSError:
    # the folder is deleted, and its uncommitted changes with it: nothing to commit, so let Claude stop
    sys.exit(0)

result = subprocess.run(["git", "status", "--porcelain"], check=False, capture_output=True, text=True)
if result.returncode != 0 or not result.stdout:
    sys.exit(0)

# added: the tflint AWS plugin makes its socket in TMPDIR; the sandbox allows sockets only in PLUGIN_UNIX_SOCKET_DIR
env = os.environ | {"TMPDIR": os.environ.get("PLUGIN_UNIX_SOCKET_DIR", folder)}

add = subprocess.run(["git", "add", "-A"], check=False, capture_output=True, text=True)
if add.returncode != 0:
    failed = add
else:
    commit = subprocess.run(
        ["git", "commit", "-q", "-m", "chore: save the work of the agent at the end of the turn"],
        check=False,
        capture_output=True,
        text=True,
        env=env,  # added
    )
    if commit.returncode == 0:
        sys.exit(0)
    failed = commit

# added: step 5, the add or the commit failed. Count this round.
with rounds.open("a") as f:
    f.write("round\n")
count = len(rounds.read_text().splitlines())

# after 3 rounds, exit 0 lets Claude stop; the user sees systemMessage
if count > 3:
    print(json.dumps({"systemMessage": "The commit failed 3 times. The changes are not committed."}))
    sys.exit(0)

# exit 2 gives the turn back to Claude, with the prek output on stderr
print(failed.stdout + failed.stderr, file=sys.stderr)
print("The commit failed. Fix the cause. Do not skip a hook without the user's yes.", file=sys.stderr)
sys.exit(2)
