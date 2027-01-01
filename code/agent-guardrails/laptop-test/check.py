#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = []
# ///
"""Checks the laptop part of agent-guardrails (#878). Run install.sh first, then this file as your normal user."""

import base64
import getpass
import http.server
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

LIB = "/usr/local/lib/guardrails-test"
NONO = f"{LIB}/bin/nono"
SPIRE_AGENT = f"{LIB}/bin/spire-agent"
SOCKET = "/run/guardrails-test-agent/api.sock"
DROP_IN = "/run/systemd/system/guardrails-test-agent.service.d"
BAO = "http://127.0.0.1:18200/v1"
AGENT = "agent-test-1"
OTHER_AGENT = "agent-test-2"
SVID_ID = "spiffe://agents.engineersdaybook.io/user/1/agent/claude"
CALL_GATEWAY = 'curl --silent --show-error --max-time 10 "$GATEWAY_BASE_URL/"'
CONNECT = f'python3 -c \'import socket; socket.socket(socket.AF_UNIX).connect("{SOCKET}"); print("connected")\''

svids: list[str] = []
failures: list[str] = []


class Gateway(http.server.BaseHTTPRequestHandler):
    """Stands in for agentgateway: it keeps the SVID of each call."""

    def do_GET(self) -> None:
        svids.append(self.headers.get("X-Agent-SVID", ""))
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, format: str, *args: object) -> None:
        pass


def run(*command: str, timeout: int = 40) -> tuple[bool, str]:
    """Runs a command. Returns if it worked, and the end of its output."""
    try:
        done = subprocess.run(command, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL, check=False)
    except subprocess.TimeoutExpired:
        return False, f"no end after {timeout} s"
    text = " ".join((done.stdout + done.stderr).split())
    return done.returncode == 0, text[-300:]


def as_agent(script: str) -> tuple[bool, str]:
    """Runs a shell script as the agent user, outside nono. This is the position after an escape from nono."""
    return run("sudo", "-u", AGENT, "sh", "-c", script)


def in_sandbox(script: str) -> tuple[bool, str]:
    """Runs a shell script where Claude runs: the agent user, in nono, with the real profile."""
    prepare = 'mkdir -p "$HOME/box/home" "$HOME/box/tmp" "$HOME/box/session" && cd "$HOME/box/session"'
    nono = f'exec {NONO} run --no-rollback --profile {LIB}/nono.json -- sh -c "$1"'
    return run("sudo", "-u", AGENT, "sh", "-c", f"{prepare} && {nono}", "sh", script)


def report(number: str, name: str, passed: bool, detail: str = "") -> None:
    print(f"{'PASS' if passed else 'FAIL'}  {number:<3} {name}" + (f"\n          {detail}" if detail else ""), flush=True)
    if not passed:
        failures.append(number)


def refused(number: str, name: str, result: tuple[bool, str]) -> None:
    worked, text = result
    report(number, f"refused: {name}", not worked, text[-160:])


def new_svid(result: tuple[bool, str], before: int) -> tuple[str, str]:
    """Returns the SPIFFE ID that reached the gateway after the call, or an empty text and the output of the call."""
    tokens = [token for token in svids[before:] if token.count(".") == 2]
    if not tokens:
        return "", result[1]
    payload = tokens[-1].split(".")[1]
    claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
    return claims["sub"], f"{claims['sub']}, lives {claims['exp'] - claims['iat']} s"


def start_spire_agent(rights: str) -> bool:
    """Restarts the SPIRE agent with these rights, and waits until it is ready."""
    run("sudo", "mkdir", "-p", DROP_IN)
    run("sudo", "sh", "-c", f"printf '[Service]\\n{rights}\\n' > {DROP_IN}/rights.conf")
    run("sudo", "systemctl", "daemon-reload")
    run("sudo", "systemctl", "restart", "guardrails-test-agent")
    for _ in range(40):
        if run(SPIRE_AGENT, "healthcheck", "-socketPath", SOCKET)[0]:
            return True
        time.sleep(0.25)
    return False


def check_start() -> None:
    print("\nClaude as the agent user")
    run("sudo", "-k")
    worked, text = run("sudo", "-n", "-u", AGENT, f"{LIB}/claude-start", "--version")
    report("1", "Claude starts with no password", worked, text[-160:])
    if subprocess.run(["sudo", "-vp", "Your password, for the other checks: "], check=False).returncode != 0:
        sys.exit("The other checks need sudo.")
    worked, text = in_sandbox("id -un")
    report("2a", "the process has the agent user", worked and AGENT in text, text[-160:])
    report(
        "2b",
        "a program cannot type into your terminal (legacy_tiocsti is 0)",
        Path("/proc/sys/dev/tty/legacy_tiocsti").read_text().strip() == "0",
    )
    refused("2c", "a direct web call from the sandbox", in_sandbox("curl --silent --show-error --fail --max-time 10 https://example.com"))


def check_svid() -> None:
    print("\nThe SVID of nono")
    levels = {
        "a normal service user": "",
        "a service user with CAP_SYS_PTRACE": "AmbientCapabilities=CAP_SYS_PTRACE",
        "root": "User=root",
    }
    for name, rights in levels.items():
        if not start_spire_agent(rights):
            print(f"INFO  7   SPIRE agent as {name}: it does not start")
            continue
        # The entries reach the SPIRE agent about 5 seconds after its start.
        end = time.monotonic() + 15
        found, detail = "", ""
        while not found and time.monotonic() < end:
            before = len(svids)
            found, detail = new_svid(in_sandbox(CALL_GATEWAY), before)
        print(f"INFO  7   SPIRE agent as {name}: {'SVID' if found else 'no SVID'}\n          {detail[-200:]}")
        if found:
            report("3", "nono gets the SVID as the agent user, and adds it to the call", found == SVID_ID)
            report("7", f"the smallest rights that work: {name}", True)
            break
    else:
        report("3", "nono gets the SVID as the agent user", False)
        return

    other = f"{NONO} run --no-rollback --profile {LIB}/other-profile.json --"
    before = len(svids)
    found, detail = new_svid(as_agent(f"cd \"$HOME/box/session\" && {other} sh -c '{CALL_GATEWAY}'"), before)
    report("4a", "control: the other profile gets an SVID as the agent user", found == SVID_ID, detail[-160:])
    with tempfile.TemporaryDirectory() as folder:
        before = len(svids)
        found, detail = new_svid(run("sh", "-c", f"cd {folder} && {other} sh -c '{CALL_GATEWAY}'"), before)
    report("4b", f"no SVID for the same nono and profile as {getpass.getuser()}", not found, detail[-200:])
    fetch = f"{SPIRE_AGENT} api fetch jwt -audience agent-guardrails -socketPath {SOCKET}"
    refused("4c", "an SVID for a different program of the agent user", as_agent(fetch))

    worked, text = as_agent(CONNECT)
    report("5a", "control: the agent user can open the SPIRE socket outside nono", worked, text[-160:])
    refused("5b", "the SPIRE socket from the sandbox", in_sandbox(CONNECT))
    worked, text = in_sandbox(f"ls -A {Path(SOCKET).parent} | wc -l")
    report("5c", "the mask hides the folder of the socket, so a race has no target", worked and text.split()[-1:] == ["0"], text[-160:])


def check_walls() -> None:
    print("\nThe walls around the agent user (outside nono, as after an escape)")
    refused("6a", "sudo to root", as_agent("sudo -n true"))
    refused("6b", "sudo to the other agent", as_agent(f"sudo -n -u {OTHER_AGENT} true"))
    refused("6c", "su to the other agent", as_agent(f"setsid --wait su {OTHER_AGENT} -s /bin/sh -c true"))
    refused("6d", "the home folder of the other agent", as_agent(f"ls /home/{OTHER_AGENT}"))
    refused("6e", "your home folder", as_agent(f"ls {Path.home()}"))
    refused("6f", "your runtime folder, with the Podman socket", as_agent(f"ls /run/user/{os.getuid()}"))
    refused("6g", "a change of the nono profile", as_agent(f"test -w {LIB}/nono.json || test -w {LIB}"))
    sleeper = subprocess.Popen(["sudo", "-u", OTHER_AGENT, "sleep", "120"], stdin=subprocess.DEVNULL)
    time.sleep(1)
    _, pid = run("pgrep", "-u", OTHER_AGENT, "-x", "sleep")
    if pid.isdigit():
        refused("6h", "a signal to a process of the other agent", as_agent(f"kill -0 {pid}"))
    else:
        report("6h", "a signal to a process of the other agent: no process to test", False, pid)
    run("sudo", "pkill", "-u", OTHER_AGENT, "-x", "sleep")
    sleeper.wait(10)


def bao(method: str, path: str, body: dict[str, int] | None = None) -> dict[str, object]:
    data = json.dumps(body).encode() if body else None
    request = urllib.request.Request(f"{BAO}/{path}", method=method, data=data)
    with urllib.request.urlopen(request, timeout=10) as answer:
        return json.load(answer)


def bao_unsealed() -> bool:
    for _ in range(60):
        try:
            if bao("GET", "sys/seal-status")["sealed"] is False:
                return True
        except (urllib.error.URLError, ConnectionError):
            pass  # OpenBao is not ready yet.
        time.sleep(0.25)
    return False


def check_bao() -> None:
    print("\nThe unseal key from the TPM")
    for _ in range(40):
        try:
            if not bao("GET", "sys/init")["initialized"]:
                bao("PUT", "sys/init", {"recovery_shares": 1, "recovery_threshold": 1})
            break
        except (urllib.error.URLError, ConnectionError):
            time.sleep(0.25)
    else:
        _, text = run("sudo", "journalctl", "--unit=guardrails-test-bao", "--lines=5", "--output=cat")
        report("8a", "OpenBao starts with the key from the TPM", False, text)
        return
    report("8a", "OpenBao starts with the key from the TPM", bao_unsealed())
    run("sudo", "systemctl", "restart", "guardrails-test-bao")
    report("8b", "OpenBao opens itself after a restart", bao_unsealed())
    refused("8c", "the agent user reads the open key", as_agent("cat /run/credentials/guardrails-test-bao.service/unseal"))
    refused(
        "8d",
        "the agent user decrypts the key file",
        as_agent("systemd-creds decrypt --name=unseal /etc/guardrails-test/unseal.cred - | wc -c | grep -qx 32"),
    )


def main() -> None:
    if not Path(NONO).exists():
        sys.exit("The test is not installed. Run ./install.sh first.")
    gateway = http.server.ThreadingHTTPServer(("127.0.0.1", 18443), Gateway)
    threading.Thread(target=gateway.serve_forever, daemon=True).start()
    check_start()
    check_svid()
    check_walls()
    check_bao()
    print(f"\n{len(failures)} failed: {', '.join(failures)}" if failures else "\nAll checks passed.")
    print(f"""
Now do these two by hand:

2d. The login and the terminal. Sign in, then look at the colors, a resize of the window and Ctrl+C:
      sudo -u {AGENT} {LIB}/claude-start

2e. Herdr. Run this in a Herdr pane, and look if Herdr shows "idle" and then "working" after a prompt:
      HERDR_AGENT=claude sh -c 'sudo -u {AGENT} {LIB}/claude-start; exit $?'
""")
    sys.exit(bool(failures))


if __name__ == "__main__":
    main()
