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
# Prints the Kustomization name and the pushed revision from the hook input.
push_revision="$(dirname "$0")/flux-push-revision.py"
# Outside the repo, because prek checks each new file in the repo.
# One kind cluster, so all sessions share one state.
state="${TMPDIR:-/tmp}/flux-health"
# The pid of the hook of the newest push. A new push stops the older wait.
pid_file="$state/wait.pid"
# One line for each red result in a row. A green result deletes the file.
red_file="$state/red-count"
# Red results in a row before the PreToolUse deny.
red_limit=3
# Convention: the Kustomization of oci://<repository>/<name>:<tag> is <name> in this namespace.
namespace="flux-system"
# Seconds for both waits together. Must be below the hook timeout (660) in managed-settings.json.
wait_seconds=600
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

# Step 3: get the Kustomization name and the pushed revision, for example vllm preview@sha256:<digest>.
# The script prints the cause on stderr. Exit 2 shows it to the agent.
target=$("$push_revision" <<<"$input") || exit 2
read -r name revision <<<"$target"

# Step 4: stop the older wait. Its hook then sees a new pid and exits 0.
# Only kubectl children: a reused pid of another process is safe.
old_pid=$(cat "$pid_file")
echo "$$" >"$pid_file"
[ -z "$old_pid" ] || pkill -P "$old_pid" -x kubectl

# Runs one kubectl wait in the background, so that a newer push can stop it.
# Only a watch: the agent never writes to the cluster.
deadline=$((SECONDS + wait_seconds))
wait_for() {
  kubectl wait "kustomization/$name" \
    --namespace="$namespace" \
    --for="$1" \
    --timeout="$((deadline - SECONDS))s" \
    >/dev/null 2>&1 &
  wait "$!"
}

# Step 5: wait for the pushed revision. Until then, Ready belongs to the older revision.
# lastAppliedRevision changes only after a good apply and health check.
# Docs: https://fluxcd.io/flux/components/kustomize/kustomizations/#last-applied-revision
wait_for "jsonpath={.status.lastAppliedRevision}=$revision"
result=$?
[ "$(cat "$pid_file")" = "$$" ] || exit 0

# Step 6: then wait for Ready on the same Kustomization.
if [ "$result" -eq 0 ]; then
  wait_for "condition=Ready"
  result=$?
  [ "$(cat "$pid_file")" = "$$" ] || exit 0
fi

# Step 7: Ready resets the count. No output and exit 0: the agent sleeps on.
if [ "$result" -eq 0 ]; then
  rm -f "$red_file"
  exit 0
fi

# Step 8: not Ready in time. Count it, print the Flux status and the newest events.
# Exit 2 wakes the agent. Claude Code shows stderr to it.
echo red >>"$red_file"
{
  echo "kustomization/$name in $namespace is not Ready with $revision. Red result $(wc -l <"$red_file") of $red_limit in a row."
  kubectl get kustomizations.kustomize.toolkit.fluxcd.io,helmreleases.helm.toolkit.fluxcd.io --all-namespaces
  kubectl events --all-namespaces --types=Warning | tail -n "$event_lines"
} >&2
exit 2
