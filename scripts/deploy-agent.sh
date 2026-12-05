#!/usr/bin/env bash
# Automated Wazuh Agent installation and enrollment for soc-target (Ubuntu 22.04)
set -euo pipefail

SIEM_IP="10.148.0.2"
AGENT_NAME="soc-target"
WAZUH_DEB="wazuh-agent_4.x.deb"

wget -q "https://packages.wazuh.com/4.x/apt/pool/main/w/wazuh-agent/${WAZUH_DEB}"
sudo dpkg -i "${WAZUH_DEB}"

# Replace manager address cleanly to prevent OSSEC XML line 0 parse errors
sudo sed -i "s|<address>.*</address>|<address>${SIEM_IP}</address>|" /var/ossec/etc/ossec.conf

# Enroll agent with manager on TCP port 1515
sudo /var/ossec/bin/agent-auth -m "${SIEM_IP}" -A "${AGENT_NAME}"

sudo systemctl daemon-reload
sudo systemctl enable wazuh-agent
sudo systemctl restart wazuh-agent
sudo systemctl status wazuh-agent --no-pager