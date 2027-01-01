#!/bin/bash
# Removes all that install.sh made. You can run it again after an error.
set -uo pipefail
sudo -vp "Your password, to remove the test: "
sudo systemctl stop guardrails-test-agent guardrails-test-server guardrails-test-bao 2> /dev/null
sudo rm -rf /run/systemd/system/guardrails-test-*
sudo systemctl daemon-reload
sudo rm -f /etc/sudoers.d/zz-guardrails-test
sudo rm -rf /usr/local/lib/guardrails-test /etc/guardrails-test /var/lib/guardrails-test
for user in agent-test-1 agent-test-2; do
    sudo pkill -KILL -u "$user" 2> /dev/null
    sudo userdel --remove "$user" 2> /dev/null
done
sudo userdel guardrails-test 2> /dev/null

left=$(
    getent passwd guardrails-test agent-test-1 agent-test-2
    sudo find /etc /usr/local /var/lib /run/systemd /home -maxdepth 3 \( -name '*guardrails-test*' -o -name 'agent-test-*' \) 2> /dev/null
)
if [ -n "$left" ]; then
    echo "These parts are still there:"
    echo "$left"
    exit 1
fi
echo "Removed. Nothing of the test is left."
