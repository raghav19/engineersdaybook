#!/usr/bin/env bash
# PreToolUse and PostToolUse hook on Bash: reports the Flux health of a preview push on kind.
# Docs: https://code.claude.com/docs/en/hooks#run-hooks-in-the-background
set -uo pipefail

# --- Variables ---

# The hook input from Claude Code, as JSON on stdin.
input=$(cat)
# PreToolUse checks the red count. PostToolUse waits for Flux.
event=$(jq -r .hook_event_name <<<"$input")
# The Bash command of the agent.
command=$(jq -r '.tool_input.command // empty' <<<"$input")
# Outside the repo, because prek checks each new file in the repo.
# One kind cluster, so all sessions share one state.
state="${TMPDIR:-/tmp}/flux-health"
# The pid of the newest kubectl wait. A new push stops the older wait.
pid_file="$state/wait.pid"
# One line for each red result in a row. A green result deletes the file.
red_file="$state/red-count"
# Red results in a row before the PreToolUse deny.
red_limit=3
# The Flux objects to wait for.
kinds="kustomizations.kustomize.toolkit.fluxcd.io,helmreleases.helm.toolkit.fluxcd.io"
# Must be below the hook timeout in managed-settings.json.
wait_timeout=600s
# The newest event lines to print on a red result.
event_lines=20

# --- Steps ---

# Step 1: act only on a push of a Flux artifact.
# shortcut: a text match only. A commit message with these words also matches.
case "$command" in
  *"flux push artifact"*) ;;
  *) exit 0 ;;
esac
mkdir -p "$state"
touch "$pid_file" "$red_file"

# Step 2: before a push, deny when the red results in a row reach the limit.
if [ "$event" = "PreToolUse" ]; then
  [ "$(wc -l <"$red_file")" -ge "$red_limit" ] || exit 0
  reason="Flux was not Ready after $red_limit pushes in a row. Stop, and write a handoff for the user. To continue, the user deletes $red_file."
  jq -n --arg reason "$reason" '{hookSpecificOutput: {
    hookEventName: "PreToolUse",
    permissionDecision: "deny",
    permissionDecisionReason: $reason
  }}'
  exit 0
fi

# Step 3: wait for Flux in the background, so that a newer push can stop it.
# Only GET and watch calls: the agent never writes to the cluster.
# TODO: wait for the pushed digest in lastAppliedRevision. Ready can come from the older revision.
# Check: on kind, push a bad change right after a green push.
old_pid=$(cat "$pid_file")
kubectl wait "$kinds" \
  --for=condition=Ready \
  --all \
  --all-namespaces \
  --timeout="$wait_timeout" \
  >/dev/null 2>&1 &
wait_pid=$!
echo "$wait_pid" >"$pid_file"

# Step 4: stop the older wait. Its hook then sees a new pid and exits 0.
# The name check keeps a reused pid of another process safe.
if [ -n "$old_pid" ] && [ "$(ps -o comm= -p "$old_pid")" = "kubectl" ]; then
  kill "$old_pid"
fi
wait "$wait_pid"
result=$?

# Step 5: a newer push stopped this wait. Its hook gives the result.
[ "$(cat "$pid_file")" = "$wait_pid" ] || exit 0

# Step 6: Ready resets the count. No output and exit 0: the agent sleeps on.
if [ "$result" -eq 0 ]; then
  rm -f "$red_file"
  exit 0
fi

# Step 7: not Ready. Count the red result, print the Flux status and the newest events.
# Exit 2 wakes the agent. Claude Code shows stderr to it.
echo red >>"$red_file"
{
  echo "Flux is not Ready after the push. Red result $(wc -l <"$red_file") of $red_limit in a row."
  kubectl get "$kinds" --all-namespaces
  kubectl events --all-namespaces --types=Warning | tail -n "$event_lines"
} >&2
exit 2
