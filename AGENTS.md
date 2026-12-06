# Infrastructure Automation — Agent Guide

Personal infrastructure-as-code repository managing a home network of Raspberry Pis, an OPNsense firewall VM, a Proxmox hypervisor, and LXC containers via Ansible.

> For Ansible conventions, role creation, and testing strategy, see [AGENT_INSTRUCTIONS.md](AGENT_INSTRUCTIONS.md).

- **The queue is Linear** (team `PER`, via the global AGENTS.md). [`docs/TODO.md`](docs/TODO.md) holds the reasoning and paste-ready prompts an issue points at — it is not a second queue, and its ordering is not authoritative.
- **Before any test-environment work**, read [`docs/TESTING_GOALS.md`](docs/TESTING_GOALS.md): the four goals and which are actually built.

## Active Hosts

| Inventory Key | SSH Hostname | Platform | Function | Notes |
|---------------|-------------|----------|----------|-------|
| `dockassist` | `dockassist` | RPi | homeassistant | HA + Matter Server + Cloudflared (Docker) |
| `cobra` | `cobra` | RPi | media | Plex, Transmission, Samba |
| `hifipi` | `hifipi` | RPi | audio_playback | MPD, Shairport, Raspotify |
| `vinylstreamer` | `vinylstreamer` | RPi | audio_streaming | Icecast, Liquidsoap |
| `opnsense` | `opnsense` | FreeBSD VM | firewall | Unbound DNS, Mullvad WireGuard, CrowdSec |
| `cwwk` | `cwwk` | Debian | hypervisor | CWWK host for VMs and LXCs |
| `unifi-os-vm` | `unifi` | Debian VM | unifi_os | VM 105 — UniFi OS Server, the network controller; see [its README](ansible/roles/services/unifi_os/README.md) |
| `agent-lxc` | `10.30.40.203` | LXC | agent | CT 103 — fleet sweep + investigation; see [AGENT_LXC.md](docs/AGENT_LXC.md) |
| `workbench-lxc` | `10.30.40.207` | LXC | workbench | CT 104 — interactive Claude Code from the phone, **no fleet access**. Agent runs as `builder`, not `choco`; see [WORKBENCH.md](docs/WORKBENCH.md) |

## Key Conventions

### Ansible Patterns
- **Variables over groups** — use `enable_*` toggles, never `in group_names`
- **No dead code** — delete disabled tasks; git has history
- **Variable naming**: `enable_*` (toggles), `*_dir` (paths), `{service}_*` (config)
- **Booleans**: always `true`/`false`, never `yes`/`no`
- **Config loading order**: `group_vars/all/` → `group_vars/{platform}` → `group_vars/{function}` → host overrides
- **Handlers**: notify with exact handler name to restart services on config change
- **Templates**: Jinja2 templates in `roles/{role}/templates/` → deployed to remote host
- **New roles**: set `primary_function` in inventory — `services.yml` auto-discovers the role

### Home Assistant Specifics
- **Tado heating via direct API** — uses `presenceLock` endpoint to set home/away
  - `tado_presence.sh` calls Tado API (OAuth2 refresh + presenceLock PUT)
  - Credentials in `/config/.tado_tokens` (created once via `tado_setup.sh` on dockassist)
  - HomeKit Controller entities (`climate.tado_smart_*`) still used for monitoring only
  - Group: `group.homekit_tado_climates` (8 radiator/thermostat entities)
- **Presence detection**: Companion App only → `group.persons` (home/not_home)
  - Home trigger uses `for: minutes: 3` to debounce GPS bouncing
  - Away trigger uses `for: minutes: 10` with template `!= "home"` (treats `unknown` as away)
- **HA Jinja2 in Ansible templates**: double-escape as `{{ '{{ ha_expression }}' }}`
- **Config path on remote**: `/home/{{ infrastructure_user }}/homeassistant/`
- **Docker containers**: `home-assistant`, `matter-server`, `cloudflared`
- **Deploy command**: `ansible-playbook ansible/playbooks/services.yml --limit dockassist`

### Monitoring Scripts
- POSIX `/bin/sh` for FreeBSD compatibility
- Use `enhanced_monitoring_wrapper` for heartbeats, state tracking, Slack alerts
- Self-healing: scripts attempt auto-fix before alerting
- Cron jobs defined in Ansible role tasks
- **Cron naming**: Ansible `cron` module identifies entries by `name` — renaming a cron job creates a duplicate unless the old name is explicitly removed with `state: absent`

### Disclosure tiering (this repo is public)

Three tiers, decided by one question: **does this line shorten the path from
"be in radio or physical range" to "know which specific weakness to hit"?**

- **Tracked** — design intent, mechanisms, reasoning, RFC1918 subnets, host
  roles, decisions. Generous on purpose; this is what makes the repo worth
  showing.
- **`docs/local/`** (gitignored, never commit) — correlations and target lists:
  SSID→VLAN→isolation→PMF, console URLs/ports/auth state, MACs, third-party
  names. Start here when troubleshooting the network; `docs/local/README.md` is
  the index.
- **`vault.yml`** — keys, tokens, hashes, PSKs, WAN addressing.

A redaction in a tracked file must keep the finding and its severity, move only
the identifier, and link to where it went. Full rule in
[ARCHITECTURE_DECISIONS.md](docs/ARCHITECTURE_DECISIONS.md#disclosure-tiering--what-goes-in-a-public-repo).

### Secrets
- Ansible Vault (`vault.yml`) committed encrypted — vault password in macOS Keychain
- Templates reference vault vars as `{{ vault_* }}`
- Never hardcode tokens, passwords, or webhooks

## Deployment

```bash
# Full deploy to a Debian host (site.yml refuses opnsense; use deploy_monitoring.yml there)
ansible-playbook ansible/playbooks/site.yml --limit hostname

# Service-only update (e.g., after editing HA templates)
ansible-playbook ansible/playbooks/services.yml --limit dockassist

# Sync scripts/common/ (wrapper, health check, runaway check) to every host, plus
# the opnsense and proxmox monitoring roles. It does NOT ship a service role's
# own scripts (scripts/services/*): those deploy with services.yml for that host.
ansible-playbook ansible/playbooks/deploy_monitoring.yml
```

## SSH Access

All hosts are reachable via SSH (key-based auth). Use the **SSH Hostname** from the table above (not the inventory key). Names resolve by mDNS — there are no per-host aliases in `~/.ssh/config`. Two hosts differ from their inventory key:
- `unifi-os-vm` → `ssh unifi` (DNS; the inventory pins `ansible_host: 10.30.40.201`)
- `agent-lxc` → `ssh 10.30.40.203` (IP-pinned; no mDNS name)

**Autonomous / unattended SSH** (Claude Code, scripts, agents): always use the `-agent` hostname suffix. This uses the passphrase-free `read_agent_ed25519` key as the `read_agent` user — no `touchid-agent` biometric prompt required.
- `ssh cwwk-agent "command"` — not `ssh cwwk "command"`
- `ssh dockassist-agent "command"`, `ssh cobra-agent "command"`, etc.
- Never try to use the main user's `touchid-agent` (Secure Enclave) key for autonomous work — it will block waiting for Touch ID.

The `read_agent` user has scoped sudo rights (read-only diagnostics). Each connection fires a Slack alert (30-min cooldown) as a compensating control for the passphrase-free key.

For HA API queries: read the token from `{{ homeassistant_config_dir }}/secrets.yaml` on `dockassist`.

## Working with This Repo

- Edit templates in `ansible/roles/services/*/templates/`, then deploy with Ansible
- Never edit remote files directly — all config is managed from this repo
- Test changes with `--check --diff` before applying
- Commit only in-scope changes; don't stage unrelated files
