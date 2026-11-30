# The recipes of the repo: the agent skills, the diagram PNGs and allow-host for the sandbox. The rest of the sandbox needs no recipe: see .devcontainer/README.md.
# Part 3 has its own justfiles under code/mcp-sandbox/part-3-mcp-guardrails/; they do not fall back to this one.

set quiet


# list the recipes (the default)
[default]
help:
    just --list

# allow one host in the agent proxy at once. Run it on the host: `just allow-host docs.example.com`. See .devcontainer/README.md#allow-a-host
[positional-arguments]
[script('bash')]
allow-host host:
    set -euo pipefail
    policy=.devcontainer/policy/agent.yaml
    # Must equal the marker comment in the research section of the policy.
    marker='# just allow-host adds each new host below this line. Keep this line as it is.'
    # A plain host name only: a wildcard or a stray character would change what the policy allows, or break the YAML.
    [[ $1 =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || { echo "allow-host: use a plain host name, no wildcard" >&2; exit 1; }
    line=$(grep -nFm1 -- "$marker" "$policy" | cut -d: -f1) || { echo "allow-host: the marker line is missing in $policy" >&2; exit 1; }
    # sed -i keeps the file mode, and the proxy (uid 10001) must read the file.
    grep -qxF "        - $1" "$policy" || sed -i "${line}a\\        - $1" "$policy"
    # The reload runs in the proxy container, so the key stays out of the process list of the host. The port must equal management.listen in the policy.
    docker compose -p sandbox exec -T proxy sh -c 'wget -q -O /dev/null --header "Authorization: Bearer $IRON_MANAGEMENT_API_KEY" --post-data "" http://127.0.0.1:18085/v1/reload' \
        || { echo "allow-host: the reload failed. The proxy keeps its old policy. Check: docker logs sandbox-proxy-1" >&2; exit 1; }
    echo "The proxy allows $1 now."

# The agent skills in .claude/skills. The `skills` CLI (vercel-labs/skills) installs them and records them in skills-lock.json. See docs/agents/skills.md
# The CLI is third-party code from npm, so the version is pinned here. No telemetry. It needs Node (npx).
skills_cli := 'DISABLE_TELEMETRY=1 DO_NOT_TRACK=1 npx -y skills@1.7.4'

# make the PNG of a diagram SVG, 2x on white: `just diagram-png .devcontainer/docs/diagrams/agent-sandbox.svg`. resvg and the font come from the sandbox image. See docs/agents/diagrams.md
diagram-png svg:
    resvg --zoom 2 --background white --sans-serif-family 'Liberation Sans' {{ svg }} {{ without_extension(svg) }}.png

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
