# The recipes of the repo: the agent skills, the diagram PNGs, and proxy-reload, aws-creds and the cluster for the sandbox. The rest of the sandbox needs no recipe: see .devcontainer/README.md.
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

# The draw.io desktop CLI. On macOS: DRAWIO=/Applications/draw.io.app/Contents/MacOS/draw.io. CI sets 'xvfb-run -a drawio'.
drawio := env('DRAWIO', 'drawio')

# export each page of a .drawio file to <page name>.svg and .png next to the file, with the draw.io CLI: `just diagram-export code/gpu-inference/docs/diagrams/vpc.drawio`. See docs/agents/diagrams.md
[script('bash')]
diagram-export file:
    set -euo pipefail
    dir=$(dirname '{{ file }}')
    names=$(grep -o '<diagram [^>]*name="[^"]*"' '{{ file }}' | sed 's/.*name="\([^"]*\)"/\1/' || true)
    if [ -z "$names" ]; then echo "{{ file }}: no page with a name" >&2; exit 1; fi
    page=0
    # draw.io numbers the pages from 1. The CLI exports one page in each call.
    while IFS= read -r name; do
      page=$((page + 1))
      rm -f "$dir/$name.svg" "$dir/$name.png"
      {{ drawio }} -x -f svg -p "$page" -o "$dir/$name.svg" '{{ file }}' --no-sandbox --disable-gpu < /dev/null
      # draw.io puts a random ID in each SVG. A fixed ID gives the same file for the same page.
      sed -i.bak -E "s/ge-svg-[A-Za-z0-9_-]+/ge-svg-$name/g" "$dir/$name.svg"
      rm "$dir/$name.svg.bak"
      {{ drawio }} -x -f png -p "$page" -s 2 -b 10 -o "$dir/$name.png" '{{ file }}' --no-sandbox --disable-gpu < /dev/null
      for out in "$dir/$name.svg" "$dir/$name.png"; do
        if [ ! -s "$out" ]; then echo "{{ file }}: page $page ($name) gave no $out" >&2; exit 1; fi
      done
      echo "{{ file }}: page $page ($name) exported"
    done <<< "$names"

# The port of the reload API of the agent proxy. It must equal the port of management.listen in .devcontainer/policy/agent.yaml.
management_port := '18085'

# reload the agent proxy after you edit .devcontainer/policy/agent.yaml. Run it on the host, in your main checkout. See .devcontainer/README.md#allow-a-host
proxy-reload:
    docker compose -p sandbox exec -T proxy sh -c 'wget -q -O /dev/null --header "Authorization: Bearer $(cat /run/secrets/management-key)" --post-data "" http://127.0.0.1:{{ management_port }}/v1/reload'

# give the agent proxy the role credentials of an AWS profile: `just aws-creds` or `just aws-creds sandbox`. Run it on the host after each sandbox start, and when the role session expires. See .devcontainer/docs/networking.md#the-aws-api
[script('bash')]
aws-creds profile='admin':
    set -euo pipefail
    # The AWS CLI asks for the MFA code if the profile needs it. An SSO profile needs `aws sso login` first.
    creds=$(aws configure export-credentials --profile {{ profile }} --format process)
    # Must equal the file in .devcontainer/policy/aws-config. mv: the proxy never reads a part of the file.
    docker compose -p sandbox exec -T secrets sh -c 'cat >/tokens/AWS_CREDENTIALS.new && mv /tokens/AWS_CREDENTIALS.new /tokens/AWS_CREDENTIALS' <<<"$creds"
    echo "aws-creds: the proxy signs as profile {{ profile }} until $(jq -r .Expiration <<<"$creds")"

# create or start the k3d cluster of the sandbox, and give the agent proxy a new admin token. Run it on the host, in your main checkout, with the sandbox started. See .devcontainer/docs/networking.md#the-k3d-cluster
[script('bash')]
cluster-up:
    set -euo pipefail
    fail() { echo "cluster-up: $1" >&2; exit 1; }
    [[ $(docker info -f '{{{{.Labels}}') == *sandbox.isolated=true* ]] || fail 'a pod could reach your machine. See .devcontainer/docs/host-setup.md#the-isolated-daemon'
    docker network inspect sandbox-k3d-api >/dev/null 2>&1 || fail 'start the sandbox first'
    k3d cluster get sandbox >/dev/null 2>&1 || k3d cluster create --config .devcontainer/k3d.yaml
    # Compose can make the network again while the cluster is stopped, so always connect again.
    docker network disconnect -f sandbox-k3d-api k3d-sandbox-serverlb 2>/dev/null || true
    docker network connect sandbox-k3d-api k3d-sandbox-serverlb
    k3d cluster start sandbox
    # The admin token and the CA, for the proxy. The proxy reads the CA only at its start.
    k="kubectl --context k3d-sandbox -n kube-system"
    $k wait --for=create serviceaccount/sandbox-admin configmap/kube-root-ca.crt --timeout=60s
    $k create token sandbox-admin --duration=720h >"$XDG_RUNTIME_DIR/sandbox-kube-token"
    $k get configmap kube-root-ca.crt -o jsonpath='{.data.ca\.crt}' >"$XDG_RUNTIME_DIR/sandbox-kube-ca.crt"
    docker compose -p sandbox restart proxy

# delete the k3d cluster of the sandbox and all that is in it. Run it on the host
cluster-down:
    k3d cluster delete sandbox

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
