# The recipes of the repo: the agent skills, the diagram PNGs and proxy-reload, sandbox-start, sandbox-restart and gvisor-update for the sandbox. The rest of the sandbox needs no recipe: see .devcontainer/README.md.
# Part 3 has its own justfiles under code/mcp-sandbox/part-3-mcp-guardrails/; they do not fall back to this one.

set quiet


# list the recipes (the default)
[default]
help:
    just --list

# The agent skills in .claude/skills. The `skills` CLI (vercel-labs/skills) installs them and records them in skills-lock.json. See docs/agents/skills.md
# The CLI is third-party code from npm, so the version is pinned here. No telemetry. It needs Node (npx).
skills_cli := 'DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 npx -y skills@1.7.4'

# make the PNG of a diagram SVG, 2x on white: `just diagram-png .devcontainer/docs/diagrams/agent-sandbox.svg`. resvg and the font come from the sandbox image. See docs/agents/diagrams.md
diagram-png svg:
    resvg --zoom 2 --background white --sans-serif-family 'Liberation Sans' {{ svg }} {{ without_extension(svg) }}.png

# The port of the reload API of the agent proxy. It must equal the port of management.listen in .devcontainer/policy/agent.yaml.
management_port := '18085'

# reload the agent proxy after you edit .devcontainer/policy/agent.yaml. Run it on the host, in your main checkout. See .devcontainer/README.md#allow-a-host
proxy-reload:
    docker compose -p sandbox exec -T proxy sh -c 'wget -q -O /dev/null --header "Authorization: Bearer $IRON_MANAGEMENT_API_KEY" --post-data "" http://127.0.0.1:{{ management_port }}/v1/reload'

# restart the sandbox after you edit compose.yaml, devcontainer.json or a policy, or after a new agent image or a new gVisor. Run it on the host, in your main checkout. See .devcontainer/README.md#restart-the-sandbox
sandbox-restart:
    docker compose -p sandbox down
    {{ just_executable() }} _sandbox-up

# start the four services of the sandbox. sandbox-start and sandbox-restart run it.
_sandbox-up:
    devcontainer up --workspace-folder .

# Herdr stops waiting for its server after 15 s. A session with many workspaces takes longer to restore, so the first try can fail. The server keeps starting, so the second try connects.
# TODO: wait for `herdr status server` to show a running server instead of a second try. Check: its output when the server runs, then a start with 17 workspaces.
# start the sandbox and open Herdr in it. Run it on the host, in your main checkout. A running sandbox keeps its old containers, so an edit does not apply. To apply an edit, run sandbox-restart. See .devcontainer/README.md#quick-start
[script('bash')]
sandbox-start: _sandbox-up
    herdr() { devcontainer exec --workspace-folder . herdr; }
    herdr || herdr

# install a new gVisor on the host and restart the sandbox. It asks for sudo first. The restart stops a running agent. Run it on the host, in your main checkout. See .devcontainer/README.md#update-gvisor
[script('bash')]
gvisor-update: && sandbox-restart
    set -euo pipefail
    sudo -v -p 'sudo password (gvisor-update installs runsc into /usr/local/bin)> '
    mise upgrade github:google/gvisor
    g=$(mise where github:google/gvisor)
    sudo install -m 0755 "$g/runsc" /usr/local/bin/runsc
    sudo install -D -m 0755 -t /usr/local/bin/gvisor-bin "$g"/gvisor-bin/*
    runsc --version

# list the installed skills and where each one comes from
skills-list:
    {{ skills_cli }} list

# install skills from a GitHub repository: `just skills-add fluxcd/agent-skills gitops-knowledge`. Pin a commit with `owner/repo#<sha>` (skills-update keeps it)
[script('bash')]
skills-add repo +skills:
    set -euo pipefail
    args=()
    for s in {{ skills }}; do args+=(--skill "$s"); done
    {{ skills_cli }} add '{{ repo }}' "${args[@]}" -a claude-code -y

# move the installed skills (or the ones you name) to the newest upstream version. Read the diff before you commit: a skill changes how the agent works
skills-update *skills:
    {{ skills_cli }} update -p -y {{ skills }}

# remove skills
skills-remove +skills:
    {{ skills_cli }} remove {{ skills }} -y
