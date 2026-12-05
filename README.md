# Cloud SOC Lab & Telemetry Infrastructure

A three-node Security Operations Center (SOC) laboratory built on Google Cloud Platform (GCP) inside an isolated Virtual Private Cloud (VPC). The environment pairs a centralized Wazuh SIEM cluster with a monitored Linux workload and an isolated adversary node to simulate network discovery, execute controlled SSH credential attacks, and validate MITRE ATT&CK detections.

---

## Network & Node Topology

All inter-node communication is restricted to private RFC 1918 internal IP addresses inside an isolated GCP VPC subnet, preventing public internet exposure during adversary emulation:

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                    Isolated GCP VPC (10.148.0.0/20)                     │
│                                                                         │
│  ┌──────────────────────┐  SSH Brute-Force (TCP 22)  ┌───────────────┐  │
│  │     soc-attacker     │ ─────────────────────────► │  soc-target   │  │
│  │      10.148.0.4      │                            │  10.148.0.3   │  │
│  │   Nmap / THC-Hydra   │                            │  Wazuh Agent  │  │
│  └──────────────────────┘                            └───────┬───────┘  │
│                                                              │          │
│                                          Encrypted Telemetry │          │
│                                              (TCP 1514/1515) │          │
│                                                              ▼          │
│                                                      ┌───────────────┐  │
│                                                      │   soc-siem    │  │
│                                                      │  10.148.0.2   │  │
│                                                      │ Wazuh Cluster │  │
│                                                      └───────────────┘  │
└─────────────────────────────────────────────────────────────────────────┘
```

| Hostname | Role | OS | Internal IP | Core Services / Tooling |
| :--- | :--- | :--- | :--- | :--- |
| **soc-siem** | SIEM Command Center | Ubuntu 22.04 LTS | `10.148.0.2` | Wazuh Manager, Indexer, Dashboard |
| **soc-target** | Monitored Workload | Ubuntu 22.04 LTS | `10.148.0.3` | Wazuh Agent, OpenSSH Server |
| **soc-attacker** | Adversary Node | Ubuntu 22.04 LTS | `10.148.0.4` | THC-Hydra, Nmap, Custom Wordlists |

---

## Phase 1 Execution: Telemetry & Detection Validation (Completed)

### 1. SIEM Cluster & Agent Enrollment
* Provisioned an all-in-one Wazuh Manager, Indexer, and Dashboard node (`soc-siem`).
* Installed the Wazuh Agent on `soc-target`, configured manager routing in `/var/ossec/etc/ossec.conf`, and completed cryptographic key exchange over TCP port `1515` via `agent-auth`.
* Streamed `/var/log/auth.log` telemetry over encrypted TCP port `1514`.

### 2. Controlled Adversary Simulation
From `soc-attacker` (`10.148.0.4`), generated a targeted credential dictionary and launched a 4-thread Hydra SSH attack against `soc-target` (`10.148.0.3`) using a non-existent user (`invaliduser`):

```bash
hydra -l invaliduser -P passwords.txt ssh://10.148.0.3 -t 4
```

### 3. Alert Correlation & MITRE ATT&CK Mapping
Querying `agent.name: "soc-target" AND rule.groups: "authentication_failed"` in Wazuh Threat Hunting confirmed real-time alert generation:

* **Triggered Rule ID:** `5710` (`sshd: Attempt to login using a non-existent user`)
* **Severity Level:** Level 5 (Authentication Anomaly)
* **MITRE ATT&CK Mapping:** `T1110` (Brute Force) / `T1110.001` (Password Guessing)
* **Extracted Telemetry:**
  * `data.srcip`: `10.148.0.4`
  * `data.dstuser`: `invaliduser`
  * `agent.ip`: `10.148.0.3`

---

## Engineering Ledger: Troubleshooting & Root Cause Analysis (RCA)

| Symptom | Root Cause | Remediation |
| :--- | :--- | :--- |
| `sudo ls /var/ossec/etc/ossec.conf*` failed with `Permission denied` | Non-privileged shell expands `*` globbing before `sudo` elevates privileges on `0750` directories | Elevated to an interactive root shell (`sudo su -`) before wildcard operations |
| `ERROR: (1226): Error reading XML file 'etc/ossec.conf': (line 0)` | Template placeholder `<INTERNAL_IP_OF_SOC_SIEM>` broke XML structure | Automated in-place IP substitution via `sed` in [`scripts/deploy-agent.sh`](scripts/deploy-agent.sh) |
| Hydra failed with `[ERROR] File for passwords not found` | Minimal cloud OS images strip large wordlists (`rockyou.txt`) to save disk space | Generated a self-contained test wordlist via bash Heredoc in [`scripts/simulate-bruteforce.sh`](scripts/simulate-bruteforce.sh) |
| Hydra aborted with `target does not support password authentication` | GCP Ubuntu images enforce `PasswordAuthentication no` by default | Temporarily enabled `PasswordAuthentication yes` in `/etc/ssh/sshd_config` inside the isolated lab VPC to generate `sshd` failure logs |

---

## Security Roadmap (Planned Phases)

* **Phase 2 — Automated Active Response:** Configure Wazuh `firewall-drop` active response ([`configs/active-response-snippet.xml`](configs/active-response-snippet.xml)) to dynamically insert `iptables` `DROP` rules on `soc-target` after repeated `5710`/`5712` triggers.
* **Phase 3 — File Integrity Monitoring (FIM):** Enable real-time `syscheck` auditing across `/etc`, `/bin`, and `/sbin` to alert on unauthorized user creation (`/etc/passwd`) mapped to MITRE `T1098` (Rule `550`/`554`).
* **Phase 4 — Vulnerability Assessment:** Enable the Wazuh Vulnerability Detector module to correlate installed Ubuntu package inventories against CVE feeds.

---

## Quick Verification Commands

| Verification Check | Host | Command |
| :--- | :--- | :--- |
| Check SIEM service health | `soc-siem` | `systemctl status wazuh-manager` |
| Check Agent service health | `soc-target` | `systemctl status wazuh-agent` |
| Confirm Agent-Manager link | `soc-target` | `grep "Connected" /var/ossec/logs/ossec.log` |
| Verify SSH port reachability | `soc-attacker` | `nmap -p 22 10.148.0.3` |
| Watch live SSH auth logs | `soc-target` | `tail -f /var/log/auth.log` |