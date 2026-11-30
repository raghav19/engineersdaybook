#!/usr/bin/env bash
# Allows one host in the agent proxy at once: it adds the host to policy/agent.yaml and reloads the proxy. Run it on the host: README.md#allow-a-host
set -euo pipefail
cd "$(dirname "$0")"

host="${1:-}"
policy=policy/agent.yaml
# Must equal the marker comment in the research section of policy/agent.yaml.
marker='# allow-host.sh adds each new host below this line. Keep this line as it is.'

# A plain host name only. A wildcard or a stray character would change what the policy allows, or break the YAML. Add a wildcard by hand.
[[ $host =~ ^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$ ]] || { echo "usage: allow-host.sh <host>  (a plain host name, no wildcard)" >&2; exit 1; }

if grep -qxF "        - $host" "$policy"; then
    echo "$host is in the policy already."
else
    line=$(grep -nFm1 -- "$marker" "$policy" | cut -d: -f1)
    [ -n "$line" ] || { echo "allow-host: the marker line is missing in $policy" >&2; exit 1; }
    # sed -i keeps the file mode, and the proxy (uid 10001) must read the file.
    sed -i "${line}a\\        - $host" "$policy"
    echo "Added $host to $policy."
fi

# The reload runs inside the proxy container, so the key stays in its environment and out of the process list of the host.
docker compose -p sandbox -f compose.yaml exec -T proxy sh -c \
    'wget -q -O /dev/null --header "Authorization: Bearer $IRON_MANAGEMENT_API_KEY" --post-data "" http://127.0.0.1:18085/v1/reload' \
    || { echo "allow-host: the reload failed. The proxy keeps its old policy. Check: docker logs sandbox-proxy-1" >&2; exit 1; }
echo "The proxy allows $host now."
