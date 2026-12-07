#!/usr/bin/env bash
# The nono tests. run.sh starts this script in the container.
set -uo pipefail
node=/opt/mise/installs/node/24.23.0/bin/node
mkdir -p /tmp/work /tmp/outer
cd /tmp/work
# Writes the result of one test. A failed test does not stop the script.
step() { echo; echo "=== $1"; }

step "setup check"
nono setup --check-only -v

step "1. enforcement level"
nono run -v --profile /spike/profile.json --allow-cwd -- true

step "2. Unix socket by path outside the sandbox"
# A listener outside the sandbox, as ssh-agent.sock is.
"$node" -e "require('net').createServer(s=>s.end('hi')).listen('/tmp/outer/t.sock')" &
sleep 1
client="const c=require('net').connect('/tmp/outer/t.sock');
c.on('connect',()=>{console.log('CONNECTED');process.exit(0)});
c.on('error',e=>{console.log('BLOCKED',e.code);process.exit(1)})"
echo "without nono:"; "$node" -e "$client"
echo "with mediation:"; nono run --profile /spike/profile.json --allow-cwd -- "$node" -e "$client"

step "3. signal and environ of an outer process"
sleep 300 &
outer=$!
nono run --profile /spike/profile.json --allow-cwd -- bash -c \
  "kill -0 $outer && echo SIGNAL-OK || echo SIGNAL-BLOCKED
   cat /proc/$outer/environ >/dev/null 2>&1 && echo ENVIRON-READ || echo ENVIRON-BLOCKED"

step "4. files: write the work folder, read /tmp/outer"
nono run --profile /spike/profile.json --allow-cwd -- bash -c \
  "touch /tmp/work/f && echo WORK-WRITE-OK || echo WORK-WRITE-BLOCKED
   ls /tmp/outer >/dev/null 2>&1 && echo OUTER-READ || echo OUTER-BLOCKED"

step "5. start time, 20 runs"
time (for _ in $(seq 20); do true; done)
time (for _ in $(seq 20); do nono run --profile /spike/profile.json --allow-cwd -- true; done)
