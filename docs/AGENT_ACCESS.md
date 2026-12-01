# Agent Access — Read-Only Infrastructure Access

Read-only infrastructure access for AI agents and automation tools. Enables autonomous
investigation of any system (SSH, APIs, logs) without interactive authentication.

**Status:** Phase 2 — SSH access deployed and validated on all 7 hosts (2026-04-06). HA + Proxmox API tokens pending.

---

## Problem

SSH keys on this control machine are managed by
[`touchid-agent`](https://github.com/ignaciojimenez/touchid-agent) (this estate's own
agent; it replaced Secretive), which stores them in the macOS Secure Enclave and requires
biometric (Touch ID) authentication for every use. This is great for human-interactive SSH but blocks any unattended access —
AI agents, cron-driven scripts, or automation tools cannot SSH to hosts without a human
physically present to authenticate. The same limitation applies to API queries routed
through SSH tunnels.

---

## Architecture Overview

Two access channels, both read-only. Phased rollout:

- **Phase 2 (this implementation):** SSH to all hosts + HA API + Proxmox API
- **Phase 3 (future TODO):** OPNsense API, UniFi API, Plex API (see [Future: API Expansion](#future-api-expansion-phase-3))

```
Agent (Claude Code, scripts, automation tools)
    |
    +-- SSH (Ed25519 key, password-protected, IP-restricted)
    |     +-- dockassist   (docker ps/logs, systemctl status, journalctl)
    |     +-- cobra        (systemctl status, df, mount checks)
    |     +-- hifipi       (systemctl status, amixer, aplay -l)
    |     +-- vinylstreamer (systemctl status)
    |     +-- opnsense     (pgrep, sysctl, pfctl -s, configctl)
    |     +-- cwwk         (qm/pct status, zpool, sensors, pvesh get)
    |     +-- unifi        (systemctl status, pgrep, curl localhost)
    |
    +-- APIs (Phase 2 scope)
    |     +-- Home Assistant  :8123  (Bearer token, read-only user)
    |     +-- Proxmox         :8006  (PVEAPIToken, PVEAuditor role)
    |
    +-- APIs (Phase 3 — future TODO)
          +-- OPNsense        :443   (API key+secret, read-only group)
          +-- UniFi           :8443  (Session cookie, read-only admin)
          +-- Plex            :32400 (X-Plex-Token, read-only)
```

---

## SSH Access Design

### User: `read_agent`

| Property | Value | Rationale |
|----------|-------|-----------|
| Username | `read_agent` | Descriptive, distinct from human users |
| Shell | `/bin/sh` | POSIX — works on both Debian and FreeBSD |
| Home | `/home/read_agent` (Debian), `/usr/home/read_agent` (FreeBSD) | Minimal, no sensitive files |
| Password | disabled (locked) | Key-only auth |
| SSH key | Ed25519, NOT in `touchid-agent` | Unattended agent access is the whole point |
| Groups | `read_agent` only | No membership in `sudo`, `wheel`, `docker`, or other privileged groups |

### SSH Key Management

The agent's private key lives on the control machine at `~/.ssh/read_agent_ed25519`,
outside `touchid-agent`.

🔑 **The key has no passphrase, and that is deliberate.** Unattended access is the
entire point — a passphrase would reintroduce the human that this account exists to
remove. Verified 2026-09-01: `ssh-keygen -y -P "" -f ~/.ssh/read_agent_ed25519`
succeeds.

⚠️ **An earlier version of this document claimed the key was passphrase-encrypted
with `vault_agent_ssh_passphrase`. That was never true** — no playbook, template or
task has ever referenced that variable. It is corrected here rather than quietly
deleted, because a doc that overstates a control is worse than one that admits a
trade-off.

**What actually protects it** — four controls, all deployed and verifiable:

| Control | Where | Effect |
|---|---|---|
| `from=` source pinning | `roles/agent_access/templates/authorized_keys.j2` | Key is refused from outside the pinned range |
| Forced command | same template → `ssh_alert.sh` | **Every connection posts to Slack** (30-min cooldown) — the compensating control for the missing passphrase |
| Read-only sudo | `/etc/sudoers.d/read_agent` | `systemctl status`, `journalctl`, `ss`, `lsof`, `crontab -l`, `agent_read`. No write verb of any kind |
| Locked password, no groups | `roles/agent_access` | Key-only; no `sudo`/`wheel`/`docker` membership |

| Artifact | Location | Protection |
|----------|----------|------------|
| Private key | `~/.ssh/read_agent_ed25519` on control machine | `0600`, **no passphrase** — see above |
| Public key | `vault_agent_ssh_pubkey` in Ansible Vault | Deployed to all hosts |

The public key is deployed to all hosts via Ansible in `authorized_keys` for `read_agent`,
with a `from=` restriction limiting connections to the home LAN (`10.30.0.0/16`).

```
# authorized_keys format on each host
from="10.30.0.0/16" ssh-ed25519 AAAA... read_agent@infrastructure
```

At runtime, agents load the passphrase into their own `ssh-agent` instance and connect
using `ssh hostname-agent` aliases (see [SSH Config](#step-4--ssh-config-on-control-machine)).

### Sudo Rules — Debian Hosts (dockassist, cobra, hifipi, vinylstreamer, cwwk, unifi)

```sudoers
# /etc/sudoers.d/read_agent — deployed by Ansible
# Read-only commands only — NO restart, write, delete, or control operations

# System diagnostics (all Debian hosts)
read_agent ALL=(ALL) NOPASSWD: /usr/bin/systemctl status *
read_agent ALL=(ALL) NOPASSWD: /usr/bin/journalctl --no-pager *
read_agent ALL=(ALL) NOPASSWD: /usr/bin/journalctl -u * --no-pager *
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/ss -tlnp
read_agent ALL=(ALL) NOPASSWD: /usr/bin/lsof -i
```

### Sudo Rules — Proxmox Host (cwwk) — additional

```sudoers
# Proxmox-specific read-only commands
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/qm list
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/qm status *
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/qm config *
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/pct list
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/pct status *
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/pct config *
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/zpool status
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/zpool list
read_agent ALL=(ALL) NOPASSWD: /usr/sbin/zfs list
read_agent ALL=(ALL) NOPASSWD: /usr/bin/sensors
read_agent ALL=(ALL) NOPASSWD: /usr/bin/pvesh get *
```

### Sudo Rules — Homeassistant Host (dockassist) — additional

```sudoers
# Docker read-only commands (dockassist only)
read_agent ALL=(ALL) NOPASSWD: /usr/bin/docker ps *
read_agent ALL=(ALL) NOPASSWD: /usr/bin/docker logs *
read_agent ALL=(ALL) NOPASSWD: /usr/bin/docker inspect *
read_agent ALL=(ALL) NOPASSWD: /usr/bin/docker stats --no-stream *
```

### Sudo Rules — FreeBSD / OPNsense

```sudoers
# /usr/local/etc/sudoers.d/read_agent
read_agent ALL=(ALL) NOPASSWD: /usr/bin/pgrep *
read_agent ALL=(ALL) NOPASSWD: /sbin/pfctl -s info
read_agent ALL=(ALL) NOPASSWD: /sbin/pfctl -s state
read_agent ALL=(ALL) NOPASSWD: /sbin/pfctl -s rules
read_agent ALL=(ALL) NOPASSWD: /usr/local/sbin/configctl service list
read_agent ALL=(ALL) NOPASSWD: /usr/local/sbin/configctl unbound status
read_agent ALL=(ALL) NOPASSWD: /usr/local/sbin/configctl wireguard showconf
```

**OPNsense SSH access note:** OPNsense restricts SSH via `AllowGroups wheel` in sshd_config.
The agent user is NOT added to `wheel` (that gives unrestricted sudo via OPNsense's
`/usr/local/etc/sudoers.d/20-opnsense` which grants `%wheel ALL=(ALL) NOPASSWD: ALL`).
Instead, the Ansible role adds `read_agent` to sshd's `AllowGroups` directive.

**OPNsense sshd reload caveat:** OPNsense auto-generates `sshd_config` from
`/usr/local/etc/inc/plugins.inc.d/openssh.inc`. A full `service openssh restart` can
regenerate host keys and potentially wipe config changes. The Ansible handler uses
`service openssh onereload` (SIGHUP) instead, which re-reads the config without
regenerating keys. After any AllowGroups change, verify with `sshd -T | grep allowgroups`.

### Commands that DON'T need sudo

These are available to the agent without any sudo rules:

- `uptime`, `df -h`, `free -m`, `ps aux`, `top -bn1`, `w`
- `cat /etc/os-release`, `uname -a`, `hostname`
- `crontab -l` (own crontab)
- `sysctl` read operations (FreeBSD)
- `id`, `who`, `last` (login history)
- `ping`, `traceroute`, `dig`, `nslookup`
- `curl` (for health-check endpoints)

---

## API Access Design

### Home Assistant (dockassist:8123)

| Property | Value |
|----------|-------|
| Auth method | Long-lived access token (Bearer) |
| User | Dedicated HA user `AI Agent` (non-admin, **local only**: HA refuses its password and token from any non-local address, verified in `http/auth_util.py` 2026-11-30) |
| Token creation | See [Step 3](#step-3--create-api-userstokens-manual-one-time) for steps |
| Token storage | Ansible Vault as `vault_ha_agent_token` |
| Access scope | Everything a non-admin user can do. ⚠️ That is **not read-only**: HA has no read-only role, and `POST /api/services/...` is open to any authenticated user, so this token can switch devices. Admin-only endpoints (config, users) are refused. Read-only is a convention of the tools that use it, not a control. |

**Key endpoints:**
- `GET /api/states` — all entity states
- `GET /api/states/{entity_id}` — single entity
- `GET /api/history/period/{timestamp}` — historical data
- `GET /api/logbook/{timestamp}` — logbook entries
- `GET /api/config` — HA configuration overview
- `GET /api/` — API health check (returns 200 + `{"message": "API running."}`)

**Limitation:** HA's non-admin role is **not truly read-only**. A non-admin user cannot
manage the system (restart HA, install add-ons, manage users), but CAN call entity
services (turn on lights, toggle switches, trigger automations). HA does not currently
offer a built-in read-only role — category-based permissions exist but are experimental.

**Mitigation:** Agents using this token MUST restrict themselves to `GET` requests only.
The token is technically capable of `POST /api/services/*` calls, but agents should never
use them. This is enforced by convention, not by HA's permission model. The token exists
for reading states, history, and logs — not for controlling devices.

### Proxmox (cwwk:8006)

| Property | Value |
|----------|-------|
| Auth method | API token (`PVEAPIToken` header) |
| User | `read_agent@pve` (Proxmox local user) |
| Role | `PVEAuditor` — built-in read-only role |
| Token name | `readonly` → full ID: `read_agent@pve!readonly` |
| Token creation | See [Step 3](#step-3--create-api-userstokens-manual-one-time) for commands |
| Token storage | Ansible Vault as `vault_proxmox_agent_token` |

**Key endpoints:**
- `GET /api2/json/nodes/{node}/status` — host resource usage
- `GET /api2/json/nodes/{node}/qemu` — VM list
- `GET /api2/json/nodes/{node}/qemu/{vmid}/status/current` — VM status
- `GET /api2/json/nodes/{node}/lxc` — container list
- `GET /api2/json/nodes/{node}/lxc/{vmid}/status/current` — CT status
- `GET /api2/json/nodes/{node}/disks/zfs` — ZFS pool info
- `GET /api2/json/nodes/{node}/tasks` — recent tasks
- `GET /api2/json/cluster/status` — cluster overview

**Header format:**
```
Authorization: PVEAPIToken=read_agent@pve!readonly=<secret-uuid>
```

### Future: API Expansion (Phase 3)

The following APIs are **out of scope for Phase 2** but documented here for completeness.
SSH access to these hosts is included in Phase 2 — API access adds richer diagnostics
on top of what SSH provides.

**OPNsense (opnsense:443)** — API key + secret, HTTP Basic Auth. Create a `read_agent`
user in a `monitoring-api` group with read-only privileges. Key endpoints: system status,
interface stats, gateway health, Unbound/WireGuard status. Verify endpoints at
`https://opnsense/api-docs`. No API keys exist yet — requires UI setup.

**UniFi (unifi:8443)** — Session cookie auth (no API tokens). Create a local read-only
admin. Community-documented endpoints for device list, client stats, health, alarms.
Requires a wrapper script for session management. Self-signed TLS. Undocumented API
may change between versions.

**Plex (cobra:32400)** — `X-Plex-Token`, account-scoped (no role scoping). Current
monitoring is SSH-based (service running + port check). API would add session/library
visibility but broadens attack surface. Nice-to-have, not needed.

---

## Security Model

### Principles

1. **Read-only enforcement at every layer** — sudo allowlist, API role scoping, no write endpoints
2. **Least privilege** — each access method grants only what's needed for diagnostics
3. **No secret access** — agent user cannot read `vault.yml`, `.tado_tokens`, `secrets.yaml`, `.netrc`, SSL private keys, or any credential files
4. **Separate credentials** — agent uses its own tokens/keys, never shares human credentials
5. **Audit trail** — all agent SSH sessions logged to syslog; API access logged by each service

### What the Agent CAN Do

- SSH to any host and run read-only diagnostic commands
- Query system resource usage (CPU, memory, disk, load)
- Check service status (systemd units, Docker containers, process lists)
- Read logs (journalctl, syslog)
- Query HA and Proxmox APIs for status, health, entity states
- Correlate events across hosts

### What the Agent CANNOT Do

- Restart, stop, or start any service
- Modify any configuration file
- Create, delete, or control VMs/containers
- Execute arbitrary commands via sudo
- Read secrets, tokens, or private keys belonging to other users
- Make API calls that trigger reconfiguration or restarts
- Push code, modify crons, or deploy changes
- Access the network beyond the home LAN (no outbound from agent SSH sessions)

### Credential Storage (Phase 2 Scope)

| Credential | Vault Variable | Created By |
|-----------|----------------|------------|
| SSH public key | `vault_agent_ssh_pubkey` | Generated once, deployed to all hosts |
| HA token | `vault_ha_agent_token` | Created in HA UI, stored in vault |
| Proxmox API token | `vault_proxmox_agent_token` | Created via `pveum`, stored in vault |

### Revocation

To revoke all agent access:

1. **SSH**: `ansible all -m user -a "name=read_agent state=absent remove=yes" --become`
2. **HA**: Delete the `read_agent` user in HA UI (invalidates token)
3. **Proxmox**: `pveum user delete read_agent@pve` (invalidates token)

Each can be revoked independently. SSH key removal is also an Ansible one-liner.
To revoke SSH without removing the user, clear `authorized_keys`:
`ansible all -m file -a "path=/home/read_agent/.ssh/authorized_keys state=absent" --become`

### Audit

- **SSH**: All logins appear in `/var/log/auth.log` (Debian) or `/var/log/audit/audit_*.log` (OPNsense/FreeBSD).
  The username `read_agent` makes grep/filter trivial.
- **Proxmox**: API token usage logged in Proxmox task log and syslog.
- **HA**: API calls logged in HA system log at debug level.

**Optional enhancement:** Add a Slack notification on `read_agent` SSH login via
a PAM exec hook or a simple `~/.ssh/rc` script. Low effort, high visibility.

---

## Implementation Plan (Phase 2)

### Step 1 — Generate SSH Key Pair
```bash
# -N "" is deliberate: this key must work with no human present.
# The compensating controls are from= pinning, the forced ssh_alert.sh command,
# and read-only sudo — see "SSH Key Management" above.
ssh-keygen -t ed25519 -C "read_agent@infrastructure" \
  -f ~/.ssh/read_agent_ed25519 -N ""
# Store public key in vault as vault_agent_ssh_pubkey
```

### Step 2 — Ansible Role: `roles/agent_access`
The role handles everything cross-platform (Debian + FreeBSD):
- Creates `read_agent` user with locked password and `/bin/sh` shell
- Deploys SSH `authorized_keys` with `from=` IP restriction (public key from vault)
- Deploys platform-specific sudoers file to `/etc/sudoers.d/read_agent`
- Validates sudoers syntax with `visudo -cf %s` before applying
- On OPNsense: adds `read_agent` to sshd's `AllowGroups` (see caveats above)

Deploy to all hosts:
```bash
ansible-playbook ansible/playbooks/system/agent_access.yml
```
Or as part of a full site deploy — the role is included in `site.yml` (Phase 4b).

### Recovery — after every OPNsense firmware upgrade

**An OPNsense firmware upgrade deletes the `read_agent` account.** This is expected and unavoidable
(see `docs/ARCHITECTURE_DECISIONS.md` — OPNsense reconciles system accounts against `config.xml`, and
the config.xml route is closed to us because it forces `nologin` on any non-administrator). SSH to
opnsense as `read_agent` will fail with `Permission denied (publickey)`.

Repair is one idempotent command:

```bash
ansible-playbook ansible/playbooks/system/agent_access.yml --limit opnsense
```

Takes ~9 seconds from a fully wiped account; a second run reports `changed=0`. Verify with:

```bash
ssh opnsense-agent "id"                          # expect uid=2001(read_agent) gid=2001(read_agent)
ssh opnsense-agent "sudo cscli decisions list"   # expect no password prompt
```

Note the `--limit opnsense`: the un-limited playbook targets `all`, which will fail on any inventory
host that does not yet exist (e.g. `agent-lxc` before it is provisioned).

Symptoms and what they mean:
- `Permission denied (publickey)` → the account was deleted. Run the repair.
- Login succeeds then prints `This account is currently not available` → the account exists but its
  shell is `/usr/sbin/nologin`. Something recreated it as a non-admin `config.xml` user. Remove it
  from System → Access → Users in the UI, then run the repair.

### Step 3 — Create API Users/Tokens (Manual, One-Time)

**Home Assistant:**
1. Go to HA UI → Settings → People → Users → Add User
2. Create user `read_agent` with a strong password, **non-admin**
3. Log in as `read_agent` → Profile → Long-Lived Access Tokens → Create Token
4. Copy the token and store in vault as `vault_ha_agent_token`

**Proxmox** (run on cwwk as root or with sudo):
```bash
pveum user add read_agent@pve --comment "AI agent read-only"
pveum user token add read_agent@pve readonly --privsep 1
# Note: quote the token ID to prevent bash ! expansion
# IMPORTANT: grant PVEAuditor to BOTH the user AND the token.
# With privsep=1, effective permissions = intersection of user + token permissions.
# If only the token has the role, the intersection is empty and all API calls fail.
pveum acl modify / --users read_agent@pve --roles PVEAuditor
pveum acl modify / --tokens 'read_agent@pve!readonly' --roles PVEAuditor
```
Copy the token `value` from the output and store in vault as `vault_proxmox_agent_token`.

Store all tokens in `vault.yml`.

### Step 4 — SSH Config on Control Machine

**The problem:** If the control machine uses an SSH agent that requires interactive
authentication (e.g., `touchid-agent`, Secretive, FIDO2 keys, smartcards), the `IdentityAgent` directive
in `~/.ssh/config` forces all SSH connections through that agent — including agent connections
that need to be unattended. A normal `-i keyfile` flag is ignored when `IdentityAgent` is set.

**The solution:** A generic `Host *-agent` pattern in `~/.ssh/config` that:
1. Disables the interactive agent for these hosts (`IdentityAgent none`)
2. Strips the `-agent` suffix from the hostname to resolve the real target
3. Uses a separate connection path to avoid conflicts with human SSH sessions

Add this block **before** any `Host *` block in `~/.ssh/config`:
```
# Agent access — bypasses interactive SSH agent for unattended connections
# Usage: ssh <hostname>-agent "command"  (e.g., ssh dockassist-agent "uptime")
# Generic: works for any resolvable hostname, no per-host config needed.
Host *-agent
    User read_agent
    IdentityFile ~/.ssh/read_agent_ed25519
    IdentityAgent SSH_AUTH_SOCK
    IdentitiesOnly yes
    ControlPath none
    ProxyCommand sh -c 'nc $(echo %h | sed s/-agent$//) %p'
    StrictHostKeyChecking accept-new
```

**How it works:**
- `ssh dockassist-agent` → `ProxyCommand` strips `-agent` → `nc dockassist 22`
- `IdentityAgent SSH_AUTH_SOCK` tells SSH to use the real `SSH_AUTH_SOCK` env var
  instead of the hardcoded interactive agent path (e.g., Secretive socket)
- `IdentitiesOnly yes` ensures only the specified key is offered, not all agent keys
- `ControlPath none` prevents multiplexing conflicts with human SSH sessions
- `StrictHostKeyChecking accept-new` auto-accepts first-time host keys for `-agent` aliases
- Adding a new host to the infrastructure requires zero SSH config changes

**Agent workflow** — no agent juggling needed, because the `Host *-agent` block sets
`IdentityAgent none` and points `IdentityFile` straight at the key:
```bash
# Just connect. The key has no passphrase and bypasses touchid-agent entirely.
# 1. Connect to any host using the -agent suffix
ssh dockassist-agent "sudo docker ps"
ssh opnsense-agent "sudo pfctl -s info"
ssh cwwk-agent "sudo qm list"
```

**If not using a biometric agent:** The `Host *-agent` block still works — it's just a convenient
alias pattern. The `IdentityAgent SSH_AUTH_SOCK` is a no-op when there's no conflicting
agent override in `Host *`. The key benefit is the hostname suffix convention and
dedicated user/key separation.

### Step 5 — Validation
All validated 2026-04-06:
- [x] SSH connects without biometric auth — all 7 hosts
- [x] Sudo commands in allowlist work — all 7 hosts
- [x] Sudo commands NOT in allowlist are denied — all 7 hosts
- [x] Cannot read other users' files — tested `secrets.yaml`, `.tado_tokens`, `.netrc`, `shadow.cfg`, `config.xml`, `.ssh/` — all denied
- [x] Proxmox API token returns node status, VM/CT list — rejects VM control (403)
- [x] HA API token returns entity states (173 entities) and config
- [x] HA API rejects admin operations (homeassistant/restart → 401)
- [ ] `from=` restriction blocks connections from outside 10.30.0.0/16 (requires off-LAN test)

**HA service call caveat (validated):** HA non-admin users CAN call entity services
(lights, switches, automations) — only system-level operations are blocked. See
[HA limitation note](#home-assistant-dockassist8123) for mitigation.

---

## Decisions (Resolved)

1. **SSH key**: Local Ed25519 key at `~/.ssh/read_agent_ed25519`, **no passphrase** —
   unattended access is the point, and a passphrase would defeat it. Outside
   `touchid-agent` for the same reason. Compensated by `from=` pinning, a forced
   command that Slack-alerts every connection, and read-only sudo.

2. **Plex API**: Out of scope. Current SSH-based monitoring (service + port check) is
   sufficient. No role-scoped tokens available. Revisit if richer monitoring is needed.

3. **UniFi/OPNsense APIs**: Out of scope for Phase 2. Start with SSH-based investigation.
   API access documented in [Future: API Expansion](#future-api-expansion-phase-3) for Phase 3.

4. **IP scoping**: Yes. `from="10.30.0.0/16"` in all `authorized_keys` entries.
   Defense-in-depth — even if the key leaks, it's only usable from the home LAN.
   Covers all VLANs since the laptop doesn't have a fixed IP.

5. **Phase 2 scope**: SSH (all 7 hosts) + HA API + Proxmox API. Lean and testable.
   Expand to OPNsense/UniFi/Plex APIs in Phase 3 as a follow-up TODO.
