#!/usr/bin/env bash
# Runs once at image build time: ../Dockerfile, stage vscode-extensions.
# It installs the extensions of ../devcontainer.json into /opt/vscode-extensions. The workbench reads them from there, read-only, with no network.
# The VS Code Server of the pinned commit does the install. It writes the extensions.json manifest, which needs no network later.
set -euo pipefail
: "${VSCODE_COMMIT:?VSCODE_COMMIT is not set}" "${VSCODE_SERVER_SHA256:?VSCODE_SERVER_SHA256 is not set}"

work=$(mktemp -d)
curl -fsSL "https://update.code.visualstudio.com/commit:$VSCODE_COMMIT/server-linux-x64/stable" -o "$work/server.tgz"
echo "$VSCODE_SERVER_SHA256  $work/server.tgz" | sha256sum -c -
mkdir "$work/server"
tar -xzf "$work/server.tgz" -C "$work/server" --strip-components=1

# The ids are the quoted strings of the array "extensions". The array has no comment line inside it.
args=()
while read -r id; do
    args+=(--install-extension "$id")
done < <(sed -n '/"extensions": *\[/,/\]/p' /tmp/devcontainer.json | grep -o '"[A-Za-z0-9_-]*\.[A-Za-z0-9_.-]*"' | tr -d '"')
[ "${#args[@]}" -gt 0 ] || { echo "no extension id in devcontainer.json" >&2; exit 1; }

"$work/server/bin/code-server" --extensions-dir /opt/vscode-extensions --user-data-dir "$work/ud" --server-data-dir "$work/sd" "${args[@]}"
rm -rf "$work"
