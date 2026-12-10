# Puts mise back on PATH in a login shell. /etc/profile resets PATH first.
# compose.yaml mounts this file at /etc/profile.d/mise.sh.
PATH="/opt/mise/shims:/opt/mise/bin:$PATH"
