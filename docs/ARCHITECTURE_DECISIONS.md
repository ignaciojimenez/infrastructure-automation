# Architecture & Strategy Decisions

Simple log of key technical decisions made in this project.

## Contents

**Standing rules.** Consult before designing anything new; each entry says what was decided and why, so a settled question is not re-litigated.

- [Infrastructure Strategy](#infrastructure-strategy)
- [Hardware Configuration](#hardware-configuration)
- [Deployment & Provisioning](#deployment--provisioning)
- [Naming Conventions](#naming-conventions)
- [Monitoring & Observability](#monitoring--observability)
- [Configuration Loading Order](#configuration-loading-order)
- [Secrets & Vault Strategy](#secrets--vault-strategy)
- [Disclosure tiering — what goes in a public repo](#disclosure-tiering--what-goes-in-a-public-repo)
- [LXC Container Management](#lxc-container-management)
- [Proxmox Host Management](#proxmox-host-management)
- [UniFi controller — UniFi OS Server in a VM (2026-11-11)](#unifi-controller--unifi-os-server-in-a-vm-2026-11-11)
- [DNS Architecture (Updated November 2025)](#dns-architecture-updated-november-2025)
- [Home Assistant Architecture (Updated November 2025)](#home-assistant-architecture-updated-november-2025)
- [Backup Strategy](#backup-strategy)
- [Agent Access](#agent-access)
- [Test Environments (2026-08-18)](#test-environments-2026-08-18)
- [Agent LXC — Fleet Observer (CT 103, 2026-07-22)](#agent-lxc--fleet-observer-ct-103-2026-07-22)

---


## Infrastructure Strategy

- **Ansible roles are self-healing** - Roles detect and fix missing configuration (e.g., hardware overlays, service configs)
- **Variables over groups** - Use feature toggles in `group_vars/` rather than inventory groups for flexibility
- **No dead code** - Delete disabled tasks, don't comment them out (git preserves history)
- **Generic scripts deploy to all hosts** - Prevents configuration drift, ensures consistency

## Hardware Configuration

- **Hardware config in Ansible, not SD card prep** - Roles configure device tree overlays, GPU settings, etc. automatically
- **Reboot handlers for hardware changes** - When firmware config changes, trigger automatic reboot
- **Resilient volume controls** - Audio mixer configuration checks available controls dynamically, doesn't fail on missing hardware

### cwwk Thermal Management (2026-06-30)

- **Why** - cwwk (Intel Core 3 N355, ~15W-class) hosts the OPNsense firewall (VM 100), so any thermal crash drops all internet. On 2026-06-30 it hard-reset with no kernel log/panic — a silicon **THERMTRIP** after a fan facing it was switched off during a heatwave. Root cause was confirmed by `package_throttle_count` (22,841 throttle events/boot; healthy ≈ 0), not by `sensors` (which reads a calm ~56°C between throttle cycles, and the kernel suppresses the throttle log line).
- **RAPL power cap** - Board ships with PL1 (sustained) = 35W into a marginal cooler. Capped PL1 to **20W** (still above the chip's 15W base TDP), PL2 (burst) left at 35W. Applied at boot by `cwwk-power-tuning.service` (oneshot, in `platform/proxmox` role); tunable via `proxmox_rapl_pl1_watts` / `enable_proxmox_power_tuning`. **No throughput cost** — at a 1 Gbps WAN the line is the bottleneck, not the CPU, so WireGuard/routing is unaffected. The cap is *insurance*: degraded airflow now throttles gracefully instead of THERMTRIP-ing.
- **Governor** - Host CPU governor set to `powersave` (intel_pstate dynamic; still boosts to max under load) — lower idle heat, no peak-performance cost.
- **KSM off** (2026-08-16, measured 2026-08-02) - `ksmtuned` is **masked** via `proxmox_disable_ksm`. KSM's page scan is continuous low-level CPU across every core, worth **~3 °C** of package temperature here — enough to matter because throttling is a *threshold* effect, not a linear one (throttles collapsed from ~3,500/hr to ~0/hr on the day it was turned off, at 0.7 °C **higher** ambient). It also pays nothing back on this guest topology: `general_profit` was **negative** (~192 MiB of rmap overhead against ~208 KiB actually shared), because cwwk runs one large FreeBSD VM plus LXCs that already share the host kernel. Masked rather than disabled because the unit ships `preset: enabled`, so `disabled` is precisely the state a rebuild undoes. Set `proxmox_disable_ksm: false` to hand KSM back if guests ever become many near-identical VMs. Any future thermal comparison on cwwk **must record `/sys/kernel/mm/ksm/run`**, or it is uninterpretable.
- **Power tuning fails loudly** (2026-08-16) - `cwwk_power_tuning.sh` reads every write back and exits non-zero on mismatch, so a rejected cap makes the oneshot unit go `failed`. Previously both writes were `|| true` and the `[ -w ]` guards skipped silently, so the unit reported success whether or not it had applied anything — and logged nothing either way, leaving no evidence of what any past boot actually set. Because firmware defaults can coincide with the targets, the script logs `before -> after` rather than just the final value: a correct reading does not prove the script did it.
- **Thermal forensics** - `save_temps.sh` (root cron `*/2`) logs temps + throttle counter to `/var/log/diagnostics/thermal-history.log` so a future thermal event is quantifiable (instantaneous-sample monitoring can't catch a fast runaway).
- **Thermal alerting** - `check_thermal.sh` (cron `*/5`, via `enhanced_monitoring_wrapper` → #home-alerts) alerts on the throttle-counter **delta** — the reliable signal. Temperature alerting was moved out of `check_proxmox_health.sh` into this dedicated check to avoid double-alerts. `check_kernel_errors.sh`'s `"temperature above threshold"` pattern is a no-op on this kernel (line suppressed) and is superseded by the counter-based check.
- **Backup I/O capped** (2026-09-06, measured) - The nightly 03:00 `vzdump` of VM 100 reads a full 64 GiB disk and is the largest recurring thermal event on the box. Capped to **100 MiB/s** via `proxmox_vzdump_bwlimit_kib` → `/etc/vzdump.conf`. Uncapped: ~288 MiB/s, 4 min, 78–79 °C mean, **125 s above 80 °C**. Capped: ~100 MiB/s, 11 min, 64 °C mean, **15 s above 80 °C**. The **peak barely moves** (86 → 85 °C) — the mechanism is *time at temperature*, so do not expect this knob to lower a maximum. ⚠️ **Never tune it by throttle-event count**: two runs with identical settings scored 48 and 79, so single-run resolution is ~±30 events and finer tuning is below the instrument's noise floor. Time-above-80 °C is the usable metric. `/etc/vzdump.conf` is the **only** place this may be set — PVE merges it as defaults for keys the job does not define (`PVE::VZDump::read_vzdump_defaults`), so a per-job `bwlimit` from the web GUI silently wins and makes edits to the file no-ops; the role strips it from every job.
- **Backup frequency is not a thermal lever** (2026-09-06, measured) - Backing up less often was proposed on wear grounds and **withdrawn on the arithmetic**. Arrhenius over a full day (Ea swept 0.5–0.9 eV; ranking stable): the backup runs at 1.8–2.8× idle wear rate for 12 minutes, adding **0.6–1.4% to a day**; nightly → weekly would save **0.5–2.1% of a week**. cwwk idles at ~53 °C for 99.2% of its life and that floor dominates total wear entirely. **The lever for long-term wear is the idle temperature — vent sizing — not the backup.** Do not re-propose reduced backup frequency as a thermal fix.
- **ZFS compression off on the backup dataset** (2026-09-06) - `rpool/var-lib-vz` stores vzdump's own zstd archives; measured `compressratio` was exactly **1.00x**, i.e. a pointless pass over ~17 GB nightly. Set via `proxmox_backup_dataset_compression`.
- **Backup retention is managed on the job, and cut to 3 daily + 2 weekly** (2026-09-17, measured) - `/var/lib/vz/dump` held **15 daily copies of VM 100 at ~17.4 GiB each = 261 GiB** on a pool at **73% capacity, 55% fragmentation** — so disk, not CPU or RAM, was what actually constrained this box. ⚠️ Unlike `bwlimit`, retention has **no usable file-level default**: `prune-backups` lives on the backup job (`pvesh get /cluster/backup`) and a job value overrides `/etc/vzdump.conf`, so the role sets it per job via `proxmox_vzdump_keep_daily` / `_keep_weekly` and compares before writing, keeping `changed=0` on a converged host. 📌 **This is a recovery decision wearing a disk decision's clothes** — the USB copy keeps only 2 generations, so the local dailies are the deeper history; `keep-weekly=2` preserves reach to a fault noticed a fortnight later for a fifth of the space. Do not conflate with the withdrawn "back up less often" proposal above: **frequency** was rejected on wear arithmetic, **retention** is about space, and the nightly job still runs.
- **Still required** - The fan is the actual fix; the cap only widens the margin. Pending: confirm cwwk's UPS topology, consider a BIOS newer than 5.27 (2024-11).

## Deployment & Provisioning

- **`site.yml` builds Debian hosts and refuses the rest before connecting; opnsense's Ansible entry point is `deploy_monitoring.yml` (2026-12-06, PER-215)** - OPNsense is configured in its GUI. Ansible's footprint there is the monitoring and backup layer (role `platform/opnsense`). `site.yml`'s phases assume a host Ansible owns, and on the firewall that host is the house's internet. Until PER-215, `site.yml` stopped on opnsense only by accident: baseline chgrp'd to a group FreeBSD lacks. Behind that sat a FreeBSD phase that would have run `pkg install` outside opnsense-update, `tzsetup`, and written `/etc/periodic.conf`. That phase is deleted. `system/site_guard.yml` is now the first play, tagged `always`, and fails any host whose `os_family` is not `debian` without contacting it. `--skip-tags always` gets past it, as it gets past bootstrap. *An accidental stop is not a control.*
- **SD card provisioning is optional** - Can flash vanilla Raspberry Pi OS and let Ansible handle everything
- **`config.txt` lives on the boot partition, at `/boot/firmware/config.txt`** (2026-08-23) - On Bookworm `/boot/config.txt` is a 112-byte placeholder whose first line reads `DO NOT EDIT THIS FILE`. Writing an overlay there fails **silently**: the file accepts the line and nothing reads it. Resolve the path from where the boot partition is actually mounted rather than hardcoding either, so the same task keeps working on Bullseye where `/boot` *is* the boot partition. Never `backup: true` on that file — Ansible names backups with colons, which vfat rejects
- **The Wi-Fi radio is not optional on every wired host** (2026-08-23) - `--no-wifi` in `rpi-provisioner` writes `dtoverlay=disable-wifi`, removing the interface. dockassist is wired but needs its radio for the Thread border-router leg above; its preset pins `disable_wifi: false`
- **SSH key management via a GitHub gist** - One raw gist lists the infrastructure user's keys: sshd reads it live (`AuthorizedKeysCommand … %u`, infra user only, 5 s timeout) and a 15-minute timer (plus every Ansible run) writes it to `authorized_keys` as the offline fallback, both through one validator that refuses an empty or malformed list. Not `github.com/<profile>.keys`: GitHub deletes account keys unused against GitHub, which is every device but the laptop (2026-10-04). Revoking a key = edit the gist, wait ≤15 min; #home-alerts shows the removed fingerprint per host (PER-182). The timer runs as the infrastructure user, not root: the account can write its own file, so root added nothing; not a write from `update_keys`, which runs pre-auth as `nobody`. Debian hosts only: OPNsense rewrites `authorized_keys` from config.xml at boot and on every user save, so its keys are set in its user manager and no task here writes that file (2026-11-26)
- **Container images pinned; Renovate proposes, a human merges and deploys** (2026-10-30, PER-149) - Every image tag is an exact release with a `# renovate:` annotation (`renovate.json`); `:latest`/`stable` plus `source: pull` froze cloudflared for five months. No automerge: merging deploys nothing here (deploys need the laptop key + Touch ID), so it would only let git drift ahead of the fleet, and it would need a bot bypass on `main-humans-only`. Home Assistant stays on `stable` behind `update_ha`
- **Third-party packages wait out a 20-day cooldown** (2026-11-02, PER-159) - Nothing is installed or proposed until it has been public 20 days, so a compromised or broken release has time to be caught and pulled first. Renovate: `minimumReleaseAge` (its defaults filter versions inside the window and skip any with no release timestamp). Dev tooling that should simply stay current floats under the same rule rather than behind a pin someone must bump: `scripts/ci/install_lint_tools.sh` installs the newest ansible-lint/ansible/shellcheck older than the cutoff (pip `--uploaded-prior-to`, which covers dependencies; GitHub release dates plus the published sha256), for CI on every job and the workbench daily
- **OS packages: Debian security + point releases unattended; the Pi repo on canaries first** (2026-11-27, PER-200) - unattended-upgrades installs what Debian's own default allows: security and point releases (corrections, about every two months), never `-updates` and never a third-party repo unless a host opts in with `custom_origins`. Manual updating was rejected as control on paper: it happened when remembered, and never as `full-upgrade`. Raspberry Pi's repo (kernel, firmware, EEPROM images, `+rpt` rebuilds of openssl/mesa) has no security label, so it is all or nothing: on for cobra, hifipi and vinylstreamer, off on dockassist (Home Assistant) until the canaries have run it. vinylstreamer blacklists `firmware-brcm80211`: it is the one Wi-Fi host, and a bad firmware there is unrecoverable remotely. The bootloader is flashed at boot only below Raspberry Pi's declared minimum version, not on every new image (seen on hifipi 2026-11-29). Proxmox stays security-only (PVE needs `full-upgrade`). Docker is never in an allowed origin
- **Ansible Vault password in macOS Keychain** - Stored under item `ansible-vault-master`, fetched by `bin/vault_pass.sh`; synced via iCloud Keychain so a fresh laptop only needs the repo clone

## Naming Conventions

- Feature toggles: `enable_*` (e.g., `enable_monitoring`)
- Directory paths: `*_dir` (e.g., `scripts_dir`, `logs_dir`)
- Service config: `{service}_*` (e.g., `mpd_port`, `icecast_password`)
- Boolean values: Always use `true`/`false`, never `yes`/`no` (ansible-lint compliance)

## Monitoring & Observability

- **A Mullvad peer is changed in the GUI and nothing else (2026-12-06)** - Changing a peer left the tunnel without routes (NL1 2026-09-14, ES1/ES2 2026-12-06), and the relay signal watched a list in group_vars regenerated by hand: two follow-up steps only the runbook knew. Now check_wg re-applies routing (`configctl interface routes configure`, which writes no config) when a gateway address or monitor does not leave by its own `wgN`, and pages only if that does not fix it; the relay signal reads the peers from the firewall's API each run. Accepted cost: the sweep's key gained *VPN: WireGuard: Status*, which can also stop WireGuard (OPNSENSE_API.md). Moving the relay check onto the firewall instead was rejected: it would lose the observer outside the firewall. Monitors stay root servers: they were not the fault.
- **check_vpn_gateway retired (2026-12-06)** - It announced "VPN gateway failover" from the default route and the first tunnel's endpoint; failover here is route-to, which neither shows, and a hand-made peer change would have paged as a failover.
- **check_wg re-alerts an unchanged fault daily, not on the 1 h ladder (2026-11-29)** - Its warnings only exist after 12 h down, so hourly reminders repeated news: one Mullvad outage plus one monitor fault posted 7 check_wg messages in 13 h, 5 of them reminders. `--alert-repeat-base=86400` for this check alone; a new or changed fault still pages at once. Accepted cost: a persisting CRITICAL (traffic-carrying group exhausted) also repeats only daily — its first page is immediate and the outage is visible without Slack.
- **check_wg proves a monitor fault with DNS through the tunnel, not a guess from the handshake (2026-11-29)** - Three of seven sustained Mullvad gateway-down spells were the monitor (Quad9, F-root, K-root stopped answering ICMP through one exit). A warned gateway with a fresh handshake now gets one query for a never-asked name to Mullvad's resolver at its gateway address, through its own tunnel: an answer blames the monitor, none the relay. Monitoring that address directly was rejected: it answers ICMP only on `.1`. Monitors stay public anycast addresses, changed by hand when the check says so.
- **Enhanced monitoring wrapper** - All checks use wrapper for heartbeats and notifications
- **Self-healing health checks** - Scripts attempt auto-fix before alerting
- **State tracking** - Monitoring tracks issue state to avoid alert fatigue
- **Platform-specific monitoring** - Each platform runs its own monitoring capabilities
- **POSIX-compliant scripts** - All scripts use `/bin/sh` for FreeBSD compatibility
- **Unified Slack webhooks** - All hosts share same monitoring/alert webhook configuration from vault
- **Auto-upgrades: pending counts are informational only** - Pending updates naturally accumulate between daily runs; only service/config issues trigger alerts
- **Persistent journald on all Pis (2026-07-14)** - `Storage=persistent` drop-in with SD-wear caps (100M total, 16M/file, compression) via the raspberrypi platform playbook (`enable_persistent_journal` toggle). Default volatile journal made the 2026-07-12 vinylstreamer reboot un-diagnosable. pstore/ramoops deliberately skipped: costs reserved RAM on 512MB Pis and wouldn't capture a power cut anyway
- **`read_agent` is in `systemd-journal` (2026-08-23)** - Persistent journald (2026-07-14, below) was added so a reboot could be diagnosed after the fact, but the tier that does the diagnosing was never given read rights, so it bought nothing for 40 days. Measured on hifipi: `read_agent` sits in no supplementary group, `journalctl -k` returns "-- No entries --", and journalctl prints the remedy itself ("Users in groups 'adm', 'systemd-journal' can see all messages"). The 2026-08-23 vinylstreamer investigation still reported "dmesg … aren't readable by this account". `systemd-journal` and not `adm`: adm additionally opens `/var/log/*` including auth logs, which a read-only investigator does not need. Debian only — FreeBSD has no journal. **Persistence without read access is not observability**
- **The vinylstreamer plug cooldown postpones a cycle, it does not cancel one (2026-08-23)** - `vinylstreamer_cycle_cooldown_hours` was enforced only at trigger time, and the trigger was a bare state-transition into `off`. Measured: the host dropped 01:58:06, the automation fired correctly at 02:13:06, refused because a cycle had run 29 min earlier, and then never re-evaluated — the cooldown expired at 07:44 with the host still down and nothing asked again, leaving it eligible-but-untried for 8 h until a human noticed. A `time_pattern` re-check every `vinylstreamer_down_after_minutes` now re-arms it, so the config's stated meaning ("at most one cycle per N hours") is what actually happens (N lowered 6 → 1 on 2026-08-24, once a refusal meant "later" rather than "never") rather than "at most one cycle per outage, none if the outage began inside the window". Repeat decisions post to #home-logging, not the watched channel, so one outage pages once per *decision* and not once per check. **A rate limit evaluated only on an edge is a veto**
- **W1 is a NetworkManager misdiagnosis, and the fix is a conf.d drop-in (2026-08-24)** - vinylstreamer's lockout is not auth, not signal loss, not a crash: the host stays fully running. Association times out (`ASSOC-REJECT status_code=16` with an **all-zero BSSID** — no AP ever answered, wpa_supplicant raised the reject itself), NM logs "association took too long", asks for new secrets, logs *"secrets exist. No new secrets needed."*, burns its retries and lands on `failed (reason 'no-secrets')` — a reason meaning "a human must intervene" — then emits no further wlan0 line for the rest of the boot. Proven running-not-halted by accident: the host's own health check ran at 16:10:02 with every service active while HA had it offline 15 min, and `uptime -s` puts the boot 25 s later. Fixed via `/etc/NetworkManager/conf.d/10-wifi-lockout.conf` (`[main] autoconnect-retries-default=0`, `[connection] wifi.powersave=2`) rather than `nmcli con modify`, because the `preconfigured` profile is Raspberry-Pi-Imager-managed and already defers both properties to the globals — so setting globals configures it without owning a profile a re-image regenerates. Values verified against `man 5 nm-settings-nmcli` on the host: *"Zero means forever, -1 means the global default (4 times if not overridden)"*, `powersave` *"disable (2)"*. **Powersave verified live; retry-forever is NOT synthetically verifiable** — `nmcli con down` blocks autoconnect by user request and a clean disassociation never reaches the retry path, so the next real lockout is the test
- **vinylstreamer is pinned to one AP on the client, not the controller (2026-11-06)** - The Nov 4 outage storm (799 association attempts, repeated plug cycles) was a controller-side "lock to AP": the other APs ignored the client's authentication, but the client still roamed to the strongest of them. Removing every pin then showed why the lock existed: the client joined the strongest AP, a wireless-mesh relay, with a strong signal and no Wi-Fi errors, yet was mostly unreachable (55 of 468 pings in an hour, six plug cycles overnight) while that AP's other clients answered every ping. The cause on the AP side is not known. Pinned on the client instead (`wifi_pinned_bssid` → NM `802-11-wireless.bssid` on the Imager profile; the value lives in vault under disclosure tiering): one setting to keep right instead of two that must agree, and bgscan cannot roam away. Written to the keyfile only, never re-activated from Ansible. **The cost: replacing that AP means updating the vault value.** The pin alone ran 19.5 h with zero Wi-Fi events. **A lock nobody can explain is evidence, not cruft: find out what it prevents before removing it**
- **Outage duration is measured from a stamped input_datetime, not from `last_changed` (2026-08-24)** - An HA restart re-creates entities and resets `last_changed`, so the recovery message announced a **22-hour** outage as "22 min" (restart 23:24, recovery 23:46), and would have *suppressed entirely* any recovery landing under the debounce after a restart. `input_datetime.vinylstreamer_offline_since` survives restarts and is stamped only on a genuine `on -> off` edge — `from: "on"` is load-bearing, since a restart walks every entity through `unavailable -> off` and would otherwise overwrite the real start time. 🔴 **An unset `input_datetime` does not read as null: it defaults to TODAY AT MIDNIGHT**, a perfectly valid timestamp, so a naive "have we stamped?" test passes on a value nobody wrote — measured, it would have reported 21.8 h. Guarded with a pre-2000 sentinel (`initial: "1970-01-01 00:00:00"`)
- **A check that cannot persist state must fail, not pass (2026-08-24)** - `check_nic_stalls.sh` alerts on a delta, so without a writable state file every run is a first run: green, exit 0, structurally incapable of alerting. It happened immediately — `/var/log/monitoring-state` is created by the **proxmox** platform role and therefore does not exist on a Pi, and the check ran clean twice on dockassist while being inert. It now refuses to run rather than pass. Two adjacent traps, both found by forcing the condition rather than reading the code: `grep -c` prints `0` **and exits 1** when there are no matches, so a `|| echo 0` fallback yields `"0\n0"` and reports a *journal read error* on precisely the healthy hosts that have never stalled; and "cannot read the journal" must be probed separately from "found nothing", or a blind check reports a clean bill of health. **Delta checks alert on the delta, never on presence** — the journal keeps historical lines forever, so a presence test fires about the same old event until it is muted
- **Reachability checks take three samples, not one (2026-08-23)** - `check_vpn.sh` used a bare `ping -c 1`, so a single dropped packet paged the watched channel; ICMP loss inside a UDP-encapsulated WireGuard tunnel is normal, not a fault. Measured on cobra: old form exits 1 after **10 s** (reproducing the alert's "Duration: 10 seconds" exactly), new `-c 3 -W 2` exits 1 after 4 s and 0 after 2 s. Per `man 8 ping`, exit 1 requires receiving *no* reply at all — the "fewer than count" clause applies only with a deadline (`-w`), which is deliberately not used — so one or two lost packets still pass. Matches `binary_sensor.vinylstreamer_online`, which already probed this way
- **Journald cap on cwwk: explicit 4G (2026-07-16)** - Same drop-in pattern via `platform/proxmox`. cwwk was already persistent but only bounded by systemd's implicit min(10% fs, 4G); made it explicit at 4G (~3 months at the observed ~1.2G/month) — cwwk is the forensics-critical host (THERMTRIP history), disk cost is ~2%. unifi-lxc persists at ~100M; opnsense is FreeBSD syslog (persistent by default) — neither needs action
- **SMART monitoring is NVMe-health, not ATA-attributes (2026-07-26)** - The two non-redundant data drives (cwwk `rpool` `/dev/nvme0n1`, cobra Plex `/dev/sda`) are both NVMe, so `check_smart_health.sh` parses the NVMe health log (`smartctl -j -x`, JSON) — `critical_warning`, `available_spare` vs the drive's own threshold, `percentage_used`, `media_errors`, temperature — not ATA attributes like reallocated-sector count. Gated per-host via `enable_smart_monitoring` + `smart_devices` (a cross-cutting `smart_monitoring` role, same shape as `agent_access`)
- **cobra T7 needs `-d sntasmedia` (2026-07-26)** - The Samsung T7 is an NVMe SSD behind an ASMedia USB bridge; plain smartctl and `-d sat` both fail to pass SMART through. Device specs carry an explicit type prefix (`sntasmedia:/dev/sda`, `nvme:/dev/nvme0n1`) so no fragile auto-detection. Boot media (SD card, USB-flash recovery) is out of scope — no useful SMART, and the recovery drive is covered by backup-freshness monitoring
- **smartd daemon masked (2026-07-26)** - The `smartmontools` package auto-enables the `smartd` daemon; we poll on-demand via cron instead, so the role masks `smartmontools.service` and clears its failed state. smartd was failing on cobra (default `DEVICESCAN` can't reach the T7 through its USB bridge) — the "failing smartmontools unit" the agent LXC surfaced. One SMART path (cron), no redundant daemon

## Configuration Loading Order

1. `group_vars/all/main.yml` - Global defaults
2. `group_vars/{platform}.yml` - Platform-specific (raspberrypi, lxc, freebsd)
3. `group_vars/{primary_function}.yml` - Role-specific (audio_playback, dns, media)
4. `hosts.yml` host overrides - Rare, only when host truly differs

## Secrets & Vault Strategy

- **Encrypted vault committed to repository** - `vault.yml` uses Ansible Vault (AES256) and is committed
  - This is a personal infrastructure repo, not a shared/team repository
  - Vault password not stored in git
  - Vault password stored locally in macOS Keychain and retrieved via a helper script referenced by `ANSIBLE_VAULT_PASSWORD_FILE`
  - The same vault password can be reused across personal Ansible-based projects
  - Provides backup of encrypted configuration via GitHub
  - Common practice for personal infrastructure-as-code repos
- **Example files for onboarding** - `vault.yml.example` and `*.ini.example` files show structure without secrets
- **No plaintext secrets** - All sensitive data (tokens, passwords, keys) in vault only

## Wireless — PMF on the IoT SSID is refused, not pending

*Decided 2026-09-02, after testing. Do not re-propose.*

The IoT SSID runs `pmf_mode=disabled` while the other four are `optional`. This is
a real weakness — without 802.11w, management frames are unauthenticated and clients
can be deauthenticated by anyone in RF range — and the segment it fronts carries the
devices that switch **heating and mains power**.

🔴 **It stays that way. The IoT devices cannot associate with PMF enabled** —
verified by the operator, not assumed from the ESP32 datasheet. Enabling it does not
harden the segment; it **removes the segment**, taking the heating and the mains
plugs offline. A control that disables what it protects is not a control.

📌 **The argument that will be made again, and why it does not reopen this.** A
future reader will notice the weakness is still present and propose fixing it. That
reasoning is *correct and already weighed*: the finding is accurate, the severity is
accurate, and the fix was tested and rejected on availability grounds. **This is an
accepted trade-off, not an oversight and not a backlog item.** It was carried as
TODO item 31 and discarded rather than deferred, precisely so nobody schedules work
that breaks the house.

**What actually limits the residual risk**, none of which depends on PMF:
- The IoT VLAN is the most restricted segment in the estate — its gateway does not
  even answer ICMP from inside it (see `docs/NETWORK.md`).
- The attack requires **RF proximity**. It is not remotely reachable.
- `pmf_mode` is advertised in the beacon, so redacting the SSID name never hid this
  from anyone in range — see the disclosure-tiering rule below for why the name was
  moved anyway.

**What would legitimately revisit it:** replacing the IoT devices with PMF-capable
hardware, or moving the mains-switching devices to a different SSID that can run
`optional`. Both are hardware/topology changes, not a toggle.

## Disclosure tiering — what goes in a public repo

*Adopted 2026-08-30, closing TODO item 24.*

This repo is **public on purpose**: it is a portfolio as much as an automation
tree. It is also the only written record of a real home network. Those two jobs
pull in opposite directions, and "write less" resolves them badly — a document
nobody can use is not a security control, it is just a worse document.

The rule is therefore **not** *how sensitive is this fact*, which produces
endless argument. It is a single discriminator:

> 🎯 **Does this line shorten the path from *"stand within radio or physical
> range"* to *"know which specific weakness to hit"*?**

A fact that is already broadcast, printed on the box, or resolvable in DNS costs
nothing to publish. A fact that **correlates** two of those — this name lands in
that segment, that segment holds the mains-power devices, this one has the weaker
setting — is the thing an attacker would otherwise have to be on site to learn.
Publish the mechanism; keep the correlation local.

**Tier 0 — publish.** Design intent, mechanisms, reasoning, failure modes,
corrections. RFC1918 subnets and VLAN purposes. Host names, roles and their
Ansible config. Decisions and the arguments behind them. Public DNS names.
*This is the tier that makes the repo worth showing, and it should stay generous.*

**Tier 1 — `docs/local/` (gitignored).** Correlations and target lists:
- SSID → VLAN → isolation → PMF mapping, and which SSID carries which weakness
- console URLs, ports, and their observed auth state (`docs/local/CONSOLES.md`)
- MAC addresses and any device↔person↔room mapping
- third parties' names, wherever they appear as identifiers
- anything that reads as "here is the soft spot, and here is where it lives"

📌 **One recorded exception, so its absence from `docs/local/` is not read as an
oversight.** The floor-lamp bulb's MAC `48f6eebd40d4` stays in
[`archive/DONE.md`](archive/DONE.md), in the parked floor-lamp finding and in the
2026-08-30 entry beside it. It is the grep key for that device in Home Assistant's
logs, so moving it breaks the one command the reopen condition depends on; and it
correlates nothing that `Shelly Duo Bulb G3` on a stated VLAN does not already
imply. **Exception, not precedent — every other MAC goes to `docs/local/`.** The
rule is that an inconsistent redaction reads as an accident, so the exception is
written down rather than left to look like one (TODO item 33, closed 2026-09-01).

**Tier 2 — vault only.** Keys, tokens, password hashes, PSKs, WAN addressing,
WireGuard public keys and endpoints. Never in a tracked file, encrypted or not,
and never in `docs/local/` either.

📌 **A redaction in a Tier 0 file must say what it hid and where it went**, or
the document rots into hints. Leave the finding, its mechanism and its severity
in place; move only the identifier. `docs/NETWORK.md` findings 8 and 9 are the
worked example.

⚠️ **Redaction narrows future exposure only.** Anything that was ever committed
stands in git history, in every clone and in every fork, and GitHub serves the
old blob at its commit SHA. A history rewrite is a separate, deliberate decision
with its own costs — it force-pushes a public repo and still cannot recall what
has been read. **Never treat a redaction as a remediation for the underlying
weakness** — moving a finding out of the repo changes who can read it, not
whether it is true.

⚠️ **But "there is always a real fix underneath" is the wrong lesson, and this
rule's own worked example is why.** This paragraph used to end *"the fix for
'PMF is disabled on that SSID' is enabling PMF"* — and PMF was then tested and
**refused** — the devices cannot associate with it enabled, so turning it on
removes the segment it was meant to protect. See
[Wireless — PMF on the IoT SSID is refused](#wireless--pmf-on-the-iot-ssid-is-refused-not-pending).
So a redaction can be the *entire available mitigation*. What the rule forbids is
redacting **instead of** asking the question — not redacting after the answer
comes back "nothing else is available".

🔒 **`docs/local/` is untracked, not unbacked — and the difference matters.**
Gitignored means *out of the public repo*, not *confined to this machine*: the
tree lives under `~/Documents`, which syncs to iCloud Drive (verified 2026-09-01
— `docs/local/` is visible there). So the tier boundary is "never in public git",
and iCloud is an acceptable home for correlations. **It is not an acceptable home
for secrets** — those stay in `vault.yml`, which is encrypted before it ever
touches any sync. If `docs/local/` ever grows something that would be expensive
to re-derive *and* must survive an Apple-account loss, put it in the R2 backup
set — see `docs/BACKUP_AND_RECOVERY.md`.

## LXC Container Management

- **Hostname resolution fix** - Early fix in bootstrap.yml adds hostname to /etc/hosts
  - Prevents sudo timeout issues caused by DNS lookup failures
  - Runs before any become operations to ensure success
  - Required for containers where hostname differs from DNS name (e.g., `unifi-lxc` vs `unifi`, retired 2026-11-20)
- **Container naming** - Proxmox adds `-lxc` suffix, DNS uses friendly names
  - Container: `unifi-lxc` (actual hostname), DNS: `unifi` (user-friendly network name), until its retirement
  - Handled automatically in inventory (`ansible_host` override)

## Proxmox Host Management

- **Inventory keys must match real hostnames** - bootstrap.yml writes `inventory_hostname` into `/etc/hosts`; a mismatch (e.g., key `proxmox` vs real hostname `cwwk`) corrupts hostname resolution and breaks sudo/PVE API
- **Skip hostname management for Proxmox** - Proxmox manages its own hostname for cluster/API identity; bootstrap guards hostname tasks with `when: platform_type != 'proxmox'`

## UniFi controller — UniFi OS Server in a VM (2026-11-11)

- **Off the standalone Network Application, not up it.** 9.4 is end of life.
  10.6 is reportedly the standalone app's last release, and Network 11 ships
  only on UniFi OS Server (secondary sources; Ubiquiti's help page was not
  reachable). Ubiquiti's apt suites from `unifi-10.5` on are signed but empty
  (verified 2026-11-10), so apt no longer patches the standalone app past
  10.4. An in-place jump to 10.6 was the fallback in case a 9.4 backup would
  not restore into UniFi OS Server. It was never needed: the 9.4.19 `.unf`
  restored straight into Network 10.5.67 (PER-178). The procedure is in git
  history with the `unifi` role, removed 2026-11-20.
- **A Debian 13 VM, never an LXC.** The only community LXC recipe needs a
  **privileged** container on cwwk (the internet single point of failure), plus
  `/bin/su` replaced by a `runuser` wrapper and `/sbin/sysctl` replaced by one
  that swallows errors. A VM meets Ubiquiti's stated requirements (Debian 13,
  Podman ≥ 4.9.3, slirp4netns ≥ 1.2; Debian ships 5.4.2 and 1.2.1) with no
  workaround. Do not re-propose LXC.
- **Side by side, cut over by IP.** The APs report to `10.30.40.201` by IP, so
  the VM took that address at the cutover (2026-11-15) and no device needed a
  set-inform. CT 101 stayed stopped (`onboot=0`) as the rollback until the new
  controller had a backup off-host, then was destroyed (2026-11-20).
- **Updates are automatic (2026-11-20).** UniFi OS, Network and the APs'
  firmware update themselves: Ignacio's call, once the new controller had run
  quietly for days with daily off-host backups. The security fixes are why we
  left 9.4. The pinned installer only decides what a new install starts from.
- **A rebuild or move is by hand, with a person present, under a dead-man
  timer when there is something to roll back to.** The controller going down
  can take the laptop's Wi-Fi with it, exactly when a rollback is needed. A
  timer on cwwk, armed before the old controller stops and cancelled once the
  after-state is clean, rolls back on its own (a router's "commit confirmed").
  It replaced "wired only" (2026-11-15): the cable protected one thing, the
  path back, and the timer protects it without one. Runbook:
  `roles/services/unifi_os/README.md`.
- **Read-only state check is the pass/fail** for a controller change made by
  hand: `bin/unifi-state`, diffed before and after (PER-128). Automatic
  updates are not checked this way. The vaulted View Only account is enforced
  server-side: a write returns `api.err.NoPermission`.

## DNS Architecture (Updated November 2025)

- **Geo-locked domains exit via their country for every home network; the
  whole CNAME chain is listed (2026-12-13).** Rules 127 (ES) and 128 (US) take
  `USED_LAN_NETS` as source, and every Mullvad tunnel's NAT covers it, so the TV
  on VLAN 100 is routed like a laptop on VLAN 80. Unbound resolves out-of-zone
  CNAME hops itself, so a chain's CDN zones are listed too; a service that ends
  in a general-purpose CDN (Tubi → CloudFront/Akamai) is not routed rather than
  routed by luck; enumerating Tubi's CDN names was tried and removed, and the
  resolver change that would fix it is PER-242. See [NETWORK.md](NETWORK.md#per-domain-exit-by-country-spain-2026-12-07-us-2026-12-13).

- **Geo-locked domains exit via Spain, selected by DNS (2026-12-07).** A Dnsmasq
  domain entry fills the alias `ES_routed` from the answers clients receive; a
  floating rule routes that alias to `Mullvad_failover_es`. Chosen over a
  `Host(s)` FQDN alias (the firewall resolves it separately, so CDN answers
  differ; no wildcards) and over per-device proxies (TV apps ignore them).

- **A Mullvad gateway warns after 12 hours down; only a group that carries
  traffic pages at once (2026-11-25).** The standby exits are kept ready to
  switch to, so every gateway is watched, but a spell of minutes is not news:
  warning at once paged 12 times in four days, for four spells over within 40
  minutes and one real fault (ES3's monitor, 38 hours). A month of
  dpinger history put the self-healing spells at up to 7 hours and the faults
  that needed a hand at 38 hours or more. See `check_wg.sh`'s header.

- **An exhausted Mullvad group may fall back to the WAN, unencrypted — but it
  must page (2026-11-20).** No kill switch. `check_wg.sh` judges each gateway
  group by gateway status, as failover does, and goes CRITICAL when a group has
  no usable member. Two related calls, settled the same day: speed beats
  provider diversity in a group (NL1 and NL2 both xtom on purpose), and `wg1`,
  the road-warrior server, is in use and stays. See
  [NETWORK.md, Failover](NETWORK.md#failover--and-what-happens-when-a-group-runs-out).
  OPNsense 26.7.9's source says an exhausted group keeps routing to its first
  tier instead of the WAN; not tested live (2026-11-25, same section).

- **Firewall upgrades are judged by a behaviour diff, not a checklist
  (2026-11-15).** `bin/opnsense-validate pre|post` records ~220 read-only
  checks and `post` lists every one whose status or normalised value changed.
  "Is this OK?" becomes "what behaved differently?", which needs no judgement
  per check. Expected values only gate PASS/FAIL. A FAIL present in `pre` and
  unchanged in `post` does not block the upgrade, and a new one does. The
  agent sweep is read, not triggered: `post` refuses a sweep older than both
  the `pre` run and the firewall's boot.

- **cwwk: one resolver, no public fallback (2026-11-15).** The hypervisor's
  guard against depending on the firewall it hosts is `/etc/hosts` for its own
  name, not a public nameserver: its default route is OPNsense, and a resolver
  that cannot answer `internal` is not a fallback. Unbound failure is paged by
  `heartbeat_dns.sh`. See
  [NETWORK.md finding 2](NETWORK.md#2-cwwk-bypasses-the-estate-resolver--resolved).

- **DHCP: ISC → Dnsmasq (2026-11-13).** ISC DHCP is end-of-life upstream and
  in OPNsense ([docs](https://docs.opnsense.org/manual/isc.html)); per the
  26.1 series it left core for a plugin, which only defers the migration.
  **Dnsmasq over Kea** because it registers dynamic clients' names in DNS
  itself, and the estate has no internal IPv6/prefix-delegation or DHCP
  high-availability need that would favour Kea. **Design:** Unbound stays the
  resolver for every client; Dnsmasq owns DHCP and the local names under
  `internal`, on port 53053 (bound to all interfaces, not loopback only: corrected
  2026-11-15, see NETWORK.md), and Unbound forwards `internal`
  plus the 10.30.{20,40,80,100,200} reverse zones to it. Pools, 24 h leases
  and the DNS option (Unbound only) were carried over unchanged; the `local`
  search domain was dropped. **Local names live only in Dnsmasq.** The legacy
  Unbound `<host>.local` overrides are being retired — no second source of
  names. See [NETWORK.md](NETWORK.md#resolver-chain-dhcp-and-local-names-since-2026-11-13).

- **Fleet names resolve as `<host>.internal` via Dnsmasq (2026-11).** DHCP
  moved from ISC to Dnsmasq on OPNsense on 2026-11-13; Dnsmasq is now the
  single source of local names under `internal`, and Unbound forwards that
  zone (and the fleet's reverse zones) to it. The repo stopped relying on the
  hand-kept Unbound `<host>.local` overrides for two reasons: `.local` belongs
  to mDNS (RFC 6762), so any Debian host that gains libnss-mdns would send
  those lookups to multicast first and fleet resolution would break silently;
  and two sources of names drift. One variable, `fleet_dns_domain` in
  `group_vars/all/main.yml`, feeds every consumer. The agent's ssh_config and
  resolver pre-check use fully qualified names, so they never depend on a
  container's search domain. The ssh_config pins host keys with `HostKeyAlias`
  to the bare fleet name, so a domain change cannot re-open trust-on-first-use
  under `accept-new`. **Rollback:** set `fleet_dns_domain: local` and redeploy
  the agent role, while the Unbound overrides still exist.
  The laptop never used the overrides: macOS sends `.local` to mDNS only, and
  its DHCP search domain is now `internal`, so bare `cobra` resolves as
  `cobra.internal` (verified 2026-11-15). Per-host detail:
  [NETWORK.md § Name resolution](NETWORK.md#name-resolution-dnsmasq-names-under-internal).
  cwwk's `resolv.conf` and every container's `searchdomain` are kept on
  `internal` by `platform/proxmox.yml`.

- **Unbound over PiHole** - Chose OPNsense native Unbound with blocklists instead of separate PiHole LXC
  - Simpler: One service instead of two
  - Native HA: Unbound on OPNsense is already highly available
  - Same features: Blocklists + static DNS entries available in Unbound
  - Less resource usage: No extra LXC container needed
  
- **VPN-first DNS — superseded, was never live as designed.** This entry
  originally read "Primary: forward to 10.64.0.1 (Mullvad DNS via WireGuard),
  fallback: 194.242.2.3 (Mullvad public DNS when VPN down)". A 2026-08-07 audit
  ([NETWORK.md](NETWORK.md#unbound-is-fully-recursive)) found the live box has
  **no `forward-zone`/`forward-addr` at all** — Unbound resolves recursively
  from root hints and never forwarded to either address. Corrected here
  2026-09-20, prompted by Mullvad's Sept 2026 announcement that it is shutting
  down the public DNS servers behind the `194.242.2.3` fallback (by 2026-11-02,
  sponsoring Quad9 instead) — moot for this estate since that fallback was
  never wired in. The in-tunnel resolvers (`10.64.0.1/.3/.7/.11`, used only by
  `check_dns_health.sh`/`monitor_dns_failover.sh` as VPN-health probes) are a
  different, unaffected Mullvad service.
  
- **Script-based failover — kept, and rebuilt on the API (2026-12-06, PER-217).**
  Unbound forwards to the four in-tunnel Mullvad resolvers again (since
  2026-11-15), so the premise holds. The 2025 script could never fire: `choco`
  cannot write `config.xml`, and the failure was silent. Ignacio's call: keep
  the safety net, including failing open to Cloudflare. It now *enables* one
  script-owned `1.1.1.1` forwarder through the OPNsense API, as an API-only user
  holding only *Services: Unbound*, and disables it on recovery. It never edits
  `config.xml` and never touches the Mullvad entries, so GUI changes made during
  an outage survive. A narrow sudo rule was rejected: `choco` already has
  unrestricted sudo, and it would have kept the hand-edited `config.xml`. Every
  failure pages Slack. See [DNS_FAILOVER.md](DNS_FAILOVER.md).

## Home Assistant Architecture (Updated November 2025)

- **HA as central brain** - All automation logic centralized in Home Assistant
  - Bulb scenes/schedules → HA automations
  - Tado away/home mode → HA presence-based automations
  - Siri Shortcuts → Native HomeKit Bridge (no separate shortcuts needed)

- **Apple HomeKit as frontend only** - Voice control and remote access via Apple ecosystem
  - HomeKit Bridge exposes HA entities to Siri
  - HomePod Mini as Thread border router for Matter devices
  - No duplicate logic in Apple Home app

- **Matter Server as separate container** - Required for Eve sensor integration
  - Eve sensors use Matter multi-admin pairing (HomeKit + HA)
  - Thread network shared between Apple Home and HA via border router
  - Matter Server runs alongside HA container on dockassist

- **The Thread border router must be on a VLAN dockassist is on-link with** (2026-08-23)
  - dockassist has no 802.15.4 radio, so every Matter-over-Thread packet crosses
    a border router — today the HomePod "Bano"
  - The BR announces the route to the Thread mesh prefix in a **Router
    Advertisement**. RAs are link-local: they do not cross a VLAN boundary, and
    no firewall rule can substitute for one. OPNsense carries no IPv6 at all —
    three IPv6 routes, all loopback — so nothing else can supply that route
  - Moving the BR to another VLAN therefore severs every Thread device from HA,
    silently and completely. It happened on 2026-08-17; see `archive/DONE.md`
  - The HomePod stays on VLAN 20 for AirPlay reasons, so dockassist holds a
    second **IPv6-only** `wlan0` leg onto VLAN 20 (`thread_wifi_link` in the
    homeassistant role) to stay on-link with it
  - ⚠️ `ipv4.method=disabled` on that profile is load-bearing. Docker sets
    `net.ipv4.ip_forward=1` on this host; the only thing stopping dockassist
    from bridging the IoT VLAN to VLAN 20 is that `wlan0` holds no IPv4 address

- **Presence detection via Companion App + Tado fallback** - Robust dual-source tracking
  - Primary: Mobile Companion App device trackers (real-time GPS)
  - Fallback: Tado device trackers (30-minute freshness window)
  - Combined presence sensors: one `binary_sensor.<person>_presence` per tracked person,
    named from `ha_*_person_display`. Those values are vaulted — see TODO item 33 for why
    the entity IDs themselves were deliberately left alone
  - group.persons for home/away state
  - Guest mode covers a guest staying while nobody is home (2026-12-18): it disables
    automatic away, forces Tado HOME, keeps the sunset lights and silences the
    balcony-door alert. The guest gets a non-admin, `local_only` HA user that
    `scripts/services/homeassistant/guest_user.py` creates and removes. Access is
    LAN-only: no mTLS client certificate is issued to a guest. HA has no per-entity
    permissions, so the guest also sees every `person.*`, including location
  - 10-minute delay prevents false triggers

- **Cloudflare Tunnel for remote access** - Secure external access without port forwarding
  - Separate container: `cloudflared`
  - Token-based auth from Ansible vault
  - External URL: ha.ignacio.systems
  - Image pinned to an exact release (`cloudflared_version`), never `:latest` — a
    present tag is never re-pulled, so `:latest` silently froze for five months
    past a vendor security upgrade (PER-134)
  - **Gated at the edge by a client certificate, with no exceptions (2026-11-02, PER-135)** —
    mTLS is on for the hostname, and a WAF custom rule blocks any request that does not
    present a verified, unrevoked certificate from the zone's Cloudflare-managed CA:
    `not cf.tls_client_auth.cert_verified or cf.tls_client_auth.cert_revoked`. A second
    rule blocks traffic from outside a short country allowlist. There is one certificate per phone, imported
    into the Companion App, so losing a phone means revoking one certificate. The LAN path
    to `:8123` never touches Cloudflare, so certificates do not apply at home.
    - **Country allowlist, not NL-only and not deleted (2026-11-30).** NL-only locked the
      app out whenever its owner was on Wi-Fi abroad: every report was refused, presence
      froze, and the presence check paged. Deleting the rule was weighed and rejected —
      the household's call: it keeps scripted probing from the usual hostile sources off
      the certificate rule, and it is a second wall if that rule ever breaks. It is not
      a defence against anyone determined, who can rent an exit inside any listed
      country. The list holds the countries the household travels to and grows when a
      trip hits a new one (symptom: the presence check pages for that phone and
      Cloudflare shows 403s from that country). The list itself is untracked: it is a
      travel pattern.
    - **The gate is probed from the outside every 30 minutes** (`check_edge_gate.sh` on
      dockassist): a request with no certificate to `/`, `/api/`, `/auth/token` and a
      webhook path must get Cloudflare's own block page, or it pages. Anything else —
      HA answering, a 5xx from behind the WAF, a 403 that is not Cloudflare's — means the
      request got past the WAF. This replaces "the country rule narrows a hole" with
      "a hole is reported within the half hour"; the User-Agent hole ran nine months
      unnoticed. It runs from an NL exit, inside the allowlist, so only the certificate
      rule can be the one refusing it. No HTTP answer at all pages only after three runs.
    - **Refused, do not reopen: exempting the app by User-Agent.** That exception was
      added in February 2026, 22 minutes after the rule, because the iOS app could not
      present a certificate yet (support landed 2026-02-24). It let anyone in NL who sent
      `Home Assistant` in the User-Agent past mTLS, which was forced with curl
      (200 on `/`). Removed 2026-11-02; the same spoof now gets 403 on every path.
    - **The app's "certificate required" prompt does not show the gate is enforced.** The
      app asks only during onboarding over the public URL, and only because the TLS
      handshake requests a certificate, which Cloudflare does whether or not a rule enforces
      it. Onboarding over the LAN never asks. A phone migration creates a new registration.
      To verify, force a request without a certificate and read the firewall events.
    - Certificate, rule and device IDs: [`docs/local/CLOUDFLARE_MTLS.md`](local/CLOUDFLARE_MTLS.md)
      (untracked tier).

- **Docker deployment** - Not Home Assistant OS
  - Containers: `home-assistant`, `matter-server`, `cloudflared`
  - Network mode: host (required for Matter/Thread)
  - Privileged mode: enabled for USB/Bluetooth access

- **Shelly Duo G3 bulbs replace Wyze (July 2026)** - Local control over cloud dependency
  - Wyze bulbs died with HA 2026.7.0: certifi dropped the retired DigiCert Global Root CA that Wyze's cloud API still chains to (upstream Wyze bug, no local fallback)
  - Shelly integration is local push — no cloud, no optimistic-state lying, HA state reflects the device
  - Bulbs renamed in the entity registry to the previous semantic IDs (`light.floor_lamp`, `light.book_floor_lamp`, `light.table_lamp`, `light.floor_lamp_new`) so scenes, `light.all_lights`, and automations carried over unchanged
  - `wyzeapi` custom component + config entry removed

- **The TV routes the amp but never powers it** (PER-88, 2026-09-28)
  - TV is often watched without the Pioneer, so `media_player.cobi_tv_3` is out of `binary_sensor.amp_source_active` (power) and stays in `sensor.amp_active_source` (input)
  - Amp on for TV = switch the Shelly plug by hand; the RCA switcher still lands on the TV input
  - The switcher rests on TV: `amp_input_park_tv` sends `input_tv` on plug-off, so a hand-switched amp gets TV sound even if HA misses the plug-on (the switcher is powered independently of the amp)
  - Do not re-add the TV to the power sensor — that is the behaviour this reverted

- **Docker cleanup via weekly prune** - Prevents disk space issues from old images
  - `docker system prune -a -f` runs weekly via cron
  - Each HA update leaves ~2GB of old images behind
  - Weekly schedule balances cleanup frequency vs unnecessary runs
  - Use `special_time: "weekly"` in Ansible cron tasks (not `cron_day` which is day-of-month)

## Backup Strategy

- **age encryption (asymmetric)** — Public key on all hosts, private key in password manager only. Hosts can encrypt without ever seeing the secret key.
- **curlbin as offsite storage** — Simple HTTP upload/download. Encrypted backups are safe on any public endpoint.
- **USB recovery drive is supplement, not replacement** — Fast-path for "NVMe died" scenario only. curlbin offsite backups remain the primary disaster recovery path. USB and NVMe are co-located — catastrophic event loses both.
- **Mount-on-demand for USB** — fstab `nofail,x-systemd.automount` prevents boot dependency. Script mounts/unmounts around each sync. Disconnection triggers Slack alert via enhanced_monitoring_wrapper failure.
- **Two-generation rotation on USB** — `current/` and `previous/` directories. Protects against copying a corrupt vzdump while fitting within drive capacity.
- **Root-owned helper for privileged USB operations** — Follows `pve_backup_helper` pattern. Keeps sudoers rules minimal and auditable. One helper script = one sudoers entry.
- **vzdump schedule is Proxmox-managed, not Ansible** — Proxmox UI/API manages `/etc/pve/jobs.cfg`. Accepted trade-off: simpler than fighting Proxmox's own scheduler, but must be manually reconfigured after a rebuild (documented in USB recovery checklist).

## Agent Access

- **Every builder PR says what undoing it would leave behind, the filer names a suspect merge, and `bin/rollback` makes the revert (2026-12-12)** — The rollback design (ROLLBACK.md) is built through its fourth increment: the builder runs the rig revert check on each attempt and writes a harness-only `## Roll back` section, which flags and never fails; `bin/rollback <branch>` makes a local revert branch and prints the signed merge and the PR's own deploy commands, and never signs, pushes or deploys; the filer comments once when a new fault appears within 24 h after a builder merge that deploys to its host, and sets `needs/decision`. All three are unit-tested; each is proven live by its first real case.
- **The workbench's claude.ai login is watched for its end date, not blamed on reboots (2026-12-12)** — Both Remote Control outages (2026-10-27, 2026-12-11) were the login reaching its end date, which Claude Code doesn't extend with use; the reboot only exposed it, and three reboots in November kept it. An hourly probe records `loginExpiresAt` and the check pages 10 days ahead. Rejected: delaying unattended-upgrade reboots (no gain, unpatched libc on the box that runs model-written code) and a setup-token for Remote Control (the docs say it can't establish Remote Control sessions).
- **A builder unit failure is checked against main before it is blamed on the change (2026-12-06)** — PER-220 was handed back twice as "unit tests failed" for a suite main itself failed on Linux. The reason now names the failing suites. Each one is rerun on a clean worktree of main, the one the fault gate already uses, and the reason says when main fails it too. `failure.md`, which reaches a public PR, is redacted for webhook and token shapes. An attempt main broke is not counted: the poller refunds it and holds the issue until main moves past the commit it tested (Ignacio's call, 2026-12-06); the daily cap is still charged, and unknown main means keep waiting.
- **PROPOSED (2026-12-06): a bad factory deploy is rolled back by reverting its merge and rerunning the PR's own deploy commands; the rig proves the revert first** — Nothing covered a merged, deployed change that breaks a host. Roll forward through git: `git revert -m 1` of the merge, signed with `git ms`, then the PR's "Deploy, then check" commands. Main stays the truth, and the ruleset already forbids resetting it. A revert removes a task, not its effect: new files, cron entries, units and packages stay on the host. So before merge, the rig converges main, then the change, then main again, and the PR lists the difference as *Revert leaves behind*. It flags and does not fail. Rejected: hand-editing hosts, deploying an old commit without a revert, and an unattended revert PR (the deploy needs the laptop anyway). Design and first increment: [ROLLBACK.md](ROLLBACK.md).
- **Confidence grades the diagnosis; a fix that needs a person says so in its own field (2026-12-06)** — No Tier 2 plan passed the Build check from 2026-11-28 to 2026-12-05, and both repo-change plans were refused as "confidence is medium" for reasons that were not the diagnosis: PER-202's root cause was reproduced, with only side facts open (the human fix, 1768044, followed the plan), and PER-214's was medium because cwwk's exclusion list needed an owner's decision in the inventory. So **Confidence** now grades the Root cause only, and the Build spec gains **Needs a human**: `no`, or `decision|hands|hardware — <what>`, which the check refuses with the model's words as the reason (fails closed: anything but `no`/`none`, or a missing line, is refused). A fix needing a forbidden path is named in Change and refused by the existing path rule, which names it. Medium confidence is still refused: the builder's controls (a new test must fail on main, CI lint, a rig converge, a draft PR the owner merges) prove the change does what it says and deploys, not that it fixes the fault that paged, and no refusal so far was a medium diagnosis the owner wanted built. **Widens:** a plan graded medium only for loose ends, rewritten as high, now builds; whether the model grades that way is unverified until a live plan. **Rejected:** passing medium; a model judging buildability; a second forbidden-path list.
- **The builder may change per-function group_vars, and every PR requests the owner's review (2026-11-29)** — A live review of the factory found two breaks against its goal. Config faults could never be built: they are fixed in `ansible/inventory/group_vars/<function>.yml`, and the builder was refused the whole inventory (PER-202, the first real plan through the Build check, named one). And nothing announced a finished PR: no review was requested, the repo was unwatched, the filer's Linear comments carry the owner's own key, which Linear does not notify him of, and Slack got only a daily heartbeat in an unwatched channel. So: per-function `group_vars` are allowed, with `group_vars/all/` (the observer's SSH key on every host, the backup key), `agent.yml`, `workbench.yml`, vault files, `hosts.yml` and the rig inventory still refused, by one rule in `group_vars/all/main.yml` that both the harness and the Build check read. And every builder PR, fix or hand-back, requests the owner's review, which is GitHub's own notification; a request GitHub does not record fails the run. **Rejected:** allowing the whole inventory (one injected plan away from a key swap on every host); a Slack ping for PRs (a second channel for the same event, and #home-alerts is for faults); marking PRs ready instead of draft (drafts are the builder's "not merged by accident" rule; a review request on a draft does notify: forced on PR #52 on 2026-11-29 as the builder account, it landed in the owner's GitHub inbox as `review_requested`. Whether it also reaches phone or email follows his GitHub notification settings, not verified).
- **The builder attempts a fault only from a Build spec that passed a scripted check (2026-11-28)** — Any Tier 2 plan comment used to make a fault ready, so plans that said `host-action`, guessed at a repo path, or named a deployed one reached the builder, which then guessed too. Tier 2 now writes a `## Build spec` (Root cause, Confidence, Disproof, Change, Must stop, Must keep, Out of scope). `investigate.sh` checks it against the clone at the commit the model read, and stamps **Build check** on the plan, deleting any line the model wrote under that name. The builder's poller attempts only a newest plan that is a repo change and has `passed`; it hands back a failed check without spending an attempt, and leaves another Action waiting. The checks are only those a script can make: every field filled, Confidence `high`, every Change path present at that commit or marked new, Deployed matches repo not `no`. **Rejected:** checking on workbench-lxc (its only clone is writable by the code the builder tests); a model judging the spec (a second guess grading the first); building a medium-confidence spec "to see", the guess this exists to stop. **Not covered:** a spec that is complete and wrong. The builder is told to decline and name the field; whether the Must keep test was written is still for review. **Next:** a planted-fault run, end to end.
- **Tier 2 reads a clone of this repo, through file tools confined to it (2026-11-28)** — The 2026-11-27 review of 30 builder PRs traced the weak fault plans to split context: Tier 2 had the hosts and no code, so it guessed repo paths and could not read the check behind an alert (PER-196), and three plans diagnosed the wrong cause. Now `investigate.sh` refreshes a public HTTPS clone to `origin/main` before every model run, Claude Code runs in it with `Read`, `Grep` and `Glob`, and `--restricted` confines those tools to the working directory, so they cannot reach the model account's fleet key or `/proc`, where the token sits. The script stamps **Repo commit** on every plan; the model fills **Deployed matches repo** by comparing deployed files with their source, the check that would have caught the PER-180 drift. **Rejected:** a deploy key or any credential (the repo is public; nothing here should be able to push); Bash rules such as `cat <clone>/*` (a pattern per command, and the docs call argument patterns fragile); more host access, wider sudo, or a bigger model (the plans failed for want of the code, not of reach or reasoning). **Then:** the Build check, the entry above.
- **A fault's new tests must fail on main, and the builder runs Opus at high effort (2026-11-28)** — A review of all 30 builder PRs found the fault path shipping 5 of 17 real issues, against 7 of 9 for hand-written tasks. Three of the misses (PRs #38, #40, #51) passed unit tests, lint and the rig, and silenced their alert instead of fixing it. Green tests show a change agrees with its own tests, not that they exercise the fault. So the harness now runs every `tests/unit/*_test.sh` a fault attempt added or changed against main as it was, and requires at least one to fail **on an assertion** (a `✗` line); a crash without one proves nothing and is refused too. This is the deterministic half of a larger plan: Tier 2 writes a build spec with the cause, the check that would disprove it, and a must-still-fire case (after PER-201 moves Tier 2 to Claude Code). Model: Opus at high effort, Ignacio's call, because the failures were reasoning ones and runs are few and capped; the budget guard went from $3 to $10 because an Opus run is not yet measured. Rejected: applying the gate to tasks (a refactor's test may rightly pass on main); taking the builder off faults altogether, which fixes the symptom by removing the automation. **The gap:** a test that the check still alerts on the real failure passes on main too, so this gate cannot see a change that mutes the check. That is the spec's job, then a reviewer's.
- **Only the human updates `main`; agents push branches as their own identity (2026-10-11, PER-107)** — A repository ruleset, `main-humans-only`, does three things on the default branch: it restricts updates, blocks force pushes and blocks deletion. The only bypass actor is the **repository admin role**. Ignacio's own flow is unchanged: unsigned branch commits, `git ms`, a direct push to `main`, and no PR. The admin bypasses the ruleset without opening one. Verified on a throwaway repo before it touched this one:
  - the admin role is accepted as a bypass actor on a **user-owned** repo;
  - with an empty bypass list, the same pushes are refused.

  **Deploy keys are out:** a write deploy key on a user-owned repo *inherits* the admin bypass. Its push to `main` and its force push both landed, and both were refused once the bypass list was emptied. So agents need an identity that is not admin. The builder uses a **machine account**: the ToS allow one free machine account per person, and as a collaborator it gets the `write` role, which is not on the bypass list.

  A collaborator on a repo owned by another *user* cannot use a fine-grained PAT, because those only reach repos of their own resource owner (GitHub docs, "Managing your personal access tokens"). The builder therefore holds a **classic PAT scoped to `public_repo` only**, which leaves out `workflow`, with an expiry. The Claude GitHub App is an integration that is not on the bypass list, so the ruleset binds it too. That last point is reasoned, not forced. Rejected:
  - "Require signed commits": GitHub checks every commit in a push, which would break the unsigned-branch + `git ms` flow.
  - A GitHub App of our own: a token-refresh component that the fault does not need.
- **Ignacio's own requests reach the builder through a `builder` label, not an `agent/*` one (2026-10-14)** — The factory had only machine inputs: sweep and alert findings. A Todo issue labelled `builder` is now a **task**: ready at once, its description is the spec, its comments are never read, so the spec can only be changed by editing the issue. It gets the same harness and limits as a fault. Its prompt says the task cannot widen them, and asks for a decline rather than a guess. Its PR *does* link its own issue (title `<type>(PER-<n>)`, branch `builder/per-<n>`), because nothing else could put the PR on the issue: the builder's Linear key is read only, and the filer reads only `agent/fleet`. Done-on-merge is right for a task, because the merge is the owner accepting it. Every other `PER-<n>` the model writes is still de-linked. Rejected: `agent/build`, because `agent/*` is a single-select group meaning machine-owned and auto-closing, and a task stays its owner's; and reusing `agent/fleet` by hand, which would hand the filer an issue it never opened. Accepted: Linear becomes a channel that can request code from anyone with write access to the workspace. The output is only ever a draft PR that its owner reviews, the same boundary the alert intake has.
- **The builder's GitHub token does not expire, on purpose (2026-10-11)** — A 90-day expiry would buy one thing: a leaked token that nobody noticed stops working on its own. It would cost a manual rotation, re-vault and redeploy, every quarter, forever. The token is small enough that the trade goes the other way:
  - the ruleset refuses it on `main` (forced);
  - it has no `workflow` scope;
  - it can write only to repos the builder is invited to.

  What it can still do, accepted: act as `ignaciojimenez-builder` across public GitHub, so a leak means spam under that name, not damage here. To revoke it: builder account → Settings → Developer settings → Tokens (classic) → delete. Then put a new one in `vault_builder_gh_token` and run `services.yml --limit workbench-lxc --tags github`. **Do not "fix" this to a 90-day token**; reopen only if the builder gains reach beyond branches and PRs.
- **The unattended builder runs as its own Unix account, with no claude.ai login (2026-10-11, PER-85 part 2)** — The builder's harness must run the tests the model edited, so whatever that account can read, the model can. `builder` holds the claude.ai login, and on it a headless `claude -p` loaded **102 connector tools** (Gmail, Drive, Calendar, Slack, Cloudflare) — forced, by reading the `init` event, not by asking the model. So attempts run as `autobuilder`, which holds only a copy of the machine GitHub token and the rig key; a root timer holds the **read-only** Linear key and the attempt count, and hands off with `setpriv`, the Claude token in the environment, never argv. The model gets `--restricted --tools Read,Edit,Write,Glob,Grep` and `--strict-mcp-config` with an empty config: no shell, no MCP, file tools confined to the worktree (forced: reads of `~/.claude.json` and `/etc/hostname` refused). The harness, not the model, runs the unit tests and `rig_loop.sh`, with the token stripped. Limits live with root: 2 attempts per issue, 2 attempts per UTC day, 100 changed lines outside `tests/` and 400 inside it (was a single 60 until 2026-10-14: it counted the test the issue asked for, and refused PER-131's 7-line fix for its 95-line test), no vault/CI/inventory paths. Test code still runs as `autobuilder`, the residual accepted below, so the test ceiling stays: it guards against a runaway, not against review effort. Every outcome is one draft PR — `fix(fleet#<n>)` or `[hand-back] fleet#<n>` on `builder/fleet-<n>`, never a linkable `PER-<n>`, because the team's merge automation would close the issue before the deploy (2026-10-12) — which the agent-lxc filer reads without a token and comments on the issue; nothing on the workbench holds a Linear write. A merged fix that does not clear its finding is flagged for a human, never retried. Rejected: systemd mount sandboxing of `builder` (more parts, unproven in an unprivileged LXC); the model running its own tests (that hands it a shell); a decline with no PR (invisible to the filer, so silently lost). Residual, accepted: model-written test code runs as `autobuilder` and can push branches to this repo, recycle CT 198/199, and reach unauthenticated VLAN 40 services; the wrapper's Slack tokens are in its argv while it runs (PER-15).
- **Tier 1 files `agent/fleet` issues; the model never writes to Linear (2026-10-11, PER-85)** — A deterministic filer reconciles the sweep against open `agent/fleet` issues: one issue per `host.subject` key, closed after 24 h absent on sweeps that **observed** the host, never on a host that went dark. Tier 2 plans arrive as comments the filer posts. It runs as root from root's crontab, which is the one account the model cannot act as: OpenCode runs as `choco` and denies `sudo`. *(Since PER-122 the model runs as its own account, `investigator`; root still holds the key, for the same reason.)* Root therefore holds the Linear key, Read + Write on team PER only, never Admin, as a header file. Root runs only root-owned code, including a root-owned copy of the wrapper and `incident_subjects.py`, the shared key definition. Rejected: a dedicated user, which would need ACLs into `choco`'s 0700 home and buys nothing against a model that cannot `sudo`; and Tier 2 posting its own comments, which would put the key in the model's account. Operator detail is in `docs/AGENT_LXC.md`.
- **Fleet writes and signed merges stay laptop-only; everything else moves off it (2026-09-15)** — Phase C's approval gate is a forwarded Secure-Enclave key plus a biometric tap, and `git ms`/`git ts` are touch-required by design; both need a Mac in hand. So the laptop is where work is *approved*, not where it happens. Authoring, PRs, CI and read-only investigation run in two lanes: **hosted Claude Code cloud sessions** for repos that need only GitHub and Cloudflare, and a **workbench container on cwwk** for anything needing the LAN — with **no fleet access** (no `read_agent` key, no vault, no `pct`). Rejected: Coder (a control plane to secure for what tmux + Remote Control already give), growing agent-lxc into a build box (read-only by construction and holds fleet keys — see [Test Environments](#test-environments-2026-08-18) goal 3), and Claude Code self-hosted environments (Team/Enterprise only). Stages are the milestones of the *Build from anywhere* project in Linear. **This repo is deliberately in the cloud lane (2026-09-19):** the Claude GitHub App is installed here, so a phone session can branch and open PRs. That is authoring, not deploying: nothing reaches a host without an Ansible run from the laptop. The exposure it added was `main` itself, which had no branch protection. **Closed 2026-10-11 (PER-107), see the entry above:** a ruleset now refuses every non-admin push to `main`. A test session reported its open PR as "merged" and got a one-word typo fix wrong.
- **Dedicated `read_agent` user** — Separate user for autonomous agent SSH access, not reusing human credentials. Read-only sudo rules, no group memberships.
- **Passphrase-free SSH key outside `touchid-agent`** — Ed25519 key at `~/.ssh/read_agent_ed25519` on the control machine. A Secure-Enclave agent blocks unattended access *by design*, so the agent key sits outside it and carries **no passphrase** — a passphrase would reintroduce the human this account exists to remove. ⚠️ This entry previously claimed the key was passphrase-encrypted via `vault_agent_ssh_passphrase`; **that was never implemented** and the claim is corrected here rather than deleted. The real compensating controls are `from=` pinning, a forced `ssh_alert.sh` command that Slack-alerts every connection, and read-only sudo. See `docs/AGENT_ACCESS.md`.
- **IP-restricted authorized_keys** — `from=` pinning on every host, set per key in `roles/agent_access/templates/authorized_keys.j2`. ⚠️ **In practice this is `10.30.0.0/16`, not a single IP** — the laptop has no fixed address (see `docs/NETWORK.md`). So it constrains the key to the estate's RFC1918 space, not to one machine; treat it as a blast-radius limit, not an identity check. Narrowing it is TODO item 12.
- **Phased API rollout** — Phase 2: SSH + HA API + Proxmox API. Phase 3: OPNsense/UniFi/Plex APIs. Start lean, expand once SSH-based investigation proves the pattern.
- **No secret access for agents** — *(The ⚠️ that stood here, "overstated for agent-lxc until TODO item 48 is fixed", was cleared by PER-112 (2026-10-12), and since PER-122 the model runs as `investigator`, which cannot open `~/.agent/` or `/etc/agent/`; re-forced under Claude Code for PER-201.)* Agent cannot read vault files, `.tado_tokens`, `secrets.yaml`, `.netrc`, or any credential files belonging to other users.
- **SSH config aliases bypass the biometric agent** — Generic `Host *-agent` pattern uses `ProxyCommand` to strip the `-agent` suffix and **`IdentityAgent none`** (not `SSH_AUTH_SOCK`) to bypass `touchid-agent` entirely, with `IdentitiesOnly yes` so only the agent key is offered. No per-host config — `ssh anyhost-agent` works for any resolvable hostname.
- **OPNsense sshd reload, not restart** — `service openssh onereload` (SIGHUP) instead of restart. Full restart regenerates host keys and risks config overwrites by OPNsense's auto-generator.
- **`read_agent` on OPNsense is `pw`-managed and expected to be wiped by upgrades — do not try to move it into `config.xml`** — Settled 2026-07-21 after testing the config.xml route and hitting a hard wall. A firmware upgrade (26.1.9, 2026-06-13) silently deleted the Ansible-created account, leaving agent access to the firewall broken for ~3 months: `local_sync_accounts` (`auth.inc`) enumerates accounts with uid ≥ 2000 and reconciles them against `config.xml`, deleting anything not there. The obvious fix — create the user in the OPNsense user manager so it lives in `config.xml` — **does not work for a least-privilege account**: `local_user_set` (`auth.inc:351`) forces `shell` to `/usr/sbin/nologin` for any user failing `userIsAdmin()`, which is `userHasPrivilege(…, 'page-all')` — full GUI administrator. OPNsense has no concept of a non-admin account with a login shell; the `<shell>` field in `config.xml` is ignored unless the user is an admin. Tested live: the UI-created user authenticated by key and then died on `This account is currently not available`. Worse, a config.xml-managed account gets its shell reset on *every* config apply, not just upgrades. So the account stays `pw`-managed and out-of-band by design. Mitigations: recovery is one idempotent command (`ansible-playbook ansible/playbooks/system/agent_access.yml --limit opnsense`, ~9s from a fully wiped state, verified), and detection rides on the Agent LXC's Tier 1 reachability sweep. The alternative, if the repair ever becomes annoying, is to drop SSH for opnsense and use a privilege-scoped OPNsense API key (durable in config.xml, needs no shell) at the cost of losing `service -e` / `cscli` / `pfctl` diagnostics.
- **OPNsense sshd overrides live in `sshd_config.d/`, never in `sshd_config`** — `openssh.inc` regenerates `/usr/local/etc/ssh/sshd_config` from config.xml with a hardcoded `AllowGroups wheel`, so the role's former `lineinfile` edit was erased by upgrades *and* by any SSH settings change. The generated config `Include`s `/usr/local/etc/ssh/sshd_config.d/*.conf` at the very top and sshd takes the first value per keyword, so a fragment there wins. `agent_access` now ships `10-read_agent.conf`; `sshd_config` itself is left at OPNsense's native `AllowGroups wheel`, making a regeneration a no-op. Verified with `sshd -T` and a live login after reverting sshd_config to its native state.
- **Proxmox keeps the infrastructure user's password; the UI login is `choco@pam` behind TOTP (2026-10-11, PER-109)** — `ssh_hardening`'s password lock skips `platform_type == 'proxmox'`: on cwwk that password is the only console login (root is locked) and the web UI's. `choco@pam` holds `Administrator` on `/`, so root is never needed in the UI. TOTP, not WebAuthn: WebAuthn needs the browser to trust the UI's certificate, and trusting Proxmox's cluster CA would let root on cwwk intercept the laptop's HTTPS.
- **OPNsense owns its accounts, sshd, hostname, `/etc/hosts` and timezone — the playbooks leave them alone (2026-10-11, PER-104)** — Root hardening, the infrastructure user's password lock, bootstrap's sshd edits, and its hostname, hosts and timezone tasks all run only when `os_family == 'debian'`. *Corrects the earlier rule here, which kept `password_lock` on both platforms.* OPNsense unlocks root on every user sync, on purpose: *"The root account shall not be locked as this will have side-effects such as cron not working correctly"* (`auth.inc`, `local_user_set`; root has 11 cron entries on our box). It also unlocks every enabled account, and sets each FreeBSD password hash to `*`, because the GUI and console authenticate against `config.xml`. So a lock from here could not stick, and until the next sync it could break root's cron. On FreeBSD it might also refuse the infrastructure user's SSH, depending on OPNsense's PAM setup (unverified). Root's shell stays `opnsense-shell`, the console recovery menu. On 2026-10-11 `--check` found none of these locks in effect; whether one was ever applied and then undone by a sync is unknown. Separately, `site.yml` could not get past bootstrap on opnsense at all, because `/etc/ssh/sshd_config` does not exist there. Changes to OPNsense-owned state go through its API or GUI, as for `read_agent` above.
- **HA non-admin is not read-only** — HA non-admin users can call entity services (lights, switches). Only system operations (restart, add-ons) are blocked. Read-only is enforced by convention (GET requests only), not by HA permissions.
- **Proxmox privsep requires user + token ACLs** — With `--privsep 1`, effective permissions = intersection of user and token. Both must have PVEAuditor role assigned, not just the token.
- **Debounce at the detector, not in HA** — vinyl phantom-start filtering lives in `detect_audio` (3 consecutive active chunks, ~1s), which sees the raw signal; HA automations trigger instantly. Defense in depth is a cycling watchdog alert (plug on >3×/h), never a `for:` delay that would tax every real listening session.
- **MQTT push over HA polling for latency-sensitive state** — HA's MPD config entry polls (~10s, no scan_interval knob); detect_audio publishes retained play state to Mosquitto instead, cutting needle-drop→amp-on from ~10s to ~1–2s. Same pattern as raspotify's `spotify_event.sh`.
- **Broadlink codes: HA owns, Ansible seeds** — learned IR codes live in HA's `.storage` (rewritten on every `remote.learn_command`), so Ansible deploys the captured copy only when the file is missing (`force: false`) — disaster-recovery seed, not enforced state. Re-capture into the role after learning new positions.

## Test Environments (2026-08-18)

> Goals, status and gaps: [TESTING_GOALS.md](TESTING_GOALS.md). Read that before
> building anything test-related; this section is the standing rules only.

- **The revert check compares snapshots, and a list it prints flags rather than fails (2026-12-06, ROLLBACK.md § 3)**: `rig_loop.sh --revert-check <base>` converges `<base>`, the change, then `<base>` again, and diffs two snapshots: file content hashes, links and directories under `/etc`, `/usr/local`, `/opt` and `scripts_dir`, crontab entries keyed by Ansible name, installed packages, failed units. It does not compare whole-filesystem images or `--check --diff` output: images drown the answer in logs and state, and `--check` only sees tasks main still has, which is the very gap a revert leaves. Two guards stop it passing while blind. A snapshot that lists no package fails the run. A snapshot after the change prints the change's own footprint, because an empty leave-behind list means nothing unless that footprint shows the change was seen. `<base>` comes from `git archive`, never a checkout, so a shared working tree is not touched. The run fails only if `<base>` does not converge again: a one-way change can be intended, and that is a review call. Not seen: mode and ownership, data outside those paths, processes, units that are inactive without having failed.
- **Rig containers get a 10 GB rootfs, and cwwk does not alert on their disks (2026-12-05, PER-212)**: the homeassistant role's images (~3 GB) left a 4 GB container at 93%, with no room for an image update. ZFS allocates on write, so the larger quota costs nothing while idle. The price is an ~8 GB write in `health_disk_full`. cwwk's df lists the rig's root disks as its own, so `deploy_monitoring.yml` builds `DISK_IGNORE_MOUNTS` from `rig_access_vmids` when `enable_rig_access` is set. The ignored disks still print, and rpool under them stays checked.
- **The test environment has four written goals, and work must map to one** — playbook e2e against a create/destroy host, a quick throwaway host, agent self-testing, and monitoring-script regression. They were unwritten until 2026-08-18, and the consequence was a green, carefully-reviewed rig that answered a *different question* from the one that motivated building it. Nothing contradicted anything, so the drift was invisible. **A goal that is not written down cannot be missed, only forgotten.**
- **Two inventories, and neither may name the other's hosts** — the rig lives in `ansible/inventory_test/hosts.yml`, never in `hosts.yml`. `is_test_environment: true` unlocks behaviour that must not reach production: hardening keeps a spare key, root stays reachable, and the Slack tokens are deliberately dead so a rig can never post to `#home-logging` or `#home-alerts`. A container heartbeating into the fleet's channels is indistinguishable from a fleet host doing it.
- **The test inventory connects as the infrastructure user over sudo, not as root** — connecting as root makes `become` a no-op, so every privilege-escalation path in every playbook goes untested, and it drags `scripts_dir`/`logs_dir` to `/home/root` because they derive from `ansible_user`. The one deliberate exception is `TEST_CT_BARE=1` plus `-e ansible_user=root`, which is the only state in which `bootstrap.yml`'s user-creation branch runs at all.
- **Test targets are chosen on OS release, not CPU** — CT 198 (Debian 12) is the proxy for the four Raspberry Pis because the gap that a POSIX shell script trips over is coreutils/util-linux flags, `systemctl` output and python version — two major versions — not aarch64. **aarch64 and Pi hardware (ALSA, `vcgencmd`, thermal sysfs) are unfixable here**: LXC shares the host kernel, so no aarch64 container runs on x86_64 cwwk.
- **The provisioning script is deliberately not a playbook** — the container must be creatable when the inventory, the vault, or the playbooks themselves are what is being tested, so it takes no dependency on any of them. `provision_agent_lxc.yml` remains the pattern for real infrastructure.
- **Cases ARRANGE as root and EXERCISE as the infrastructure user** — arranging a fault means stopping cron, filling disks and chowning root-owned logs, so an end-to-end unprivileged run cannot even set up (measured: 8/10 `PRECONDITION FAILED`). But the fleet's checks run as the unprivileged user under cron, so a root-only exercise is blind to every permission fault. **Re-decided 2026-10-03: the runner connects as the user and arranges through `sudo`.** The 2026-08-18 refusal cited the 8/10 measurement, but that was a run with no privilege at all; sudo has the same privilege, and the old way had stopped working — `bootstrap.yml` gives root nologin, so root SSH could only reach a never-bootstrapped container. Measured on CT 199: 11/11 both ways on the same container, A/B intact, 11/11 on a converged container. `SUDO_*` is stripped because the monitoring wrapper keys its state directory on `SUDO_USER`.
- **Root SSH is not a way into a test container (2026-10-03)** — no root key except on a `TEST_CT_BARE=1` container (where root is the state under test), and `PermitRootLogin no` with no test exception, so the rig's sshd is the fleet's. It was the rig's "second way in", but a disposable host is recreated, not rescued — and bootstrap's nologin had already made it dead on any converged container.
- **The one-command loop runs on the workbench, not the laptop (2026-10-03)** — a cloud session can already edit and open a PR; reaching this LAN to prove a change converges is the only thing the workbench adds, so a laptop-only loop would make it pointless. `rig_ct create` runs the same `provision_test_container.sh` a human runs, with every value a literal rendered at deploy time — one definition of a test container, and the caller still passes nothing. The workbench's rig key does two jobs (forced command on cwwk, root on a disposable container): one holder, so a second keypair would add a file and no separation. Ansible there is a venv **pinned to the laptop's version**, because a loop on a different toolchain proves a different thing.
- **Agents propose ephemeral tests; a human runs them (2026-08-18, option (a))** — agent-lxc gets **no** `pct create/destroy/exec` and **no** Linux-reachable vault. Scoped `pct` on the 198/199 range would be a narrow grant, but the vault half is not: `bin/vault_pass.sh` is macOS Keychain, and making it reachable on Linux moves fleet secrets from "behind a Touch ID prompt on one laptop" to "readable by a long-running network service that executes model output" — buying only the removal of a human tap. **Reassess once goal 1's one-command loop exists**; do not widen it incrementally without re-deciding in TESTING_GOALS.md.

## Agent LXC — Fleet Observer (CT 103, 2026-07-22)

- **`pct` over the Proxmox API for provisioning** — `community.general.proxmox` needs an API token with CT-create rights plus `proxmoxer` on the control node, to drive the same operations `pct` already exposes over the SSH path every other play in this repo uses. One provisioning playbook (`provision_agent_lxc.yml`) targeting `proxmox_hosts` keeps the credential surface unchanged. Idempotency comes from guarding each mutating step on live `pct`/`pveam` state, so a re-run is `changed=0`.
- **Provisioning hands over a key-reachable host, not a password-reachable one** — `bootstrap.yml` only creates `.ssh` and installs GitHub keys inside its "connected as root" block, but it runs "Lock password authentication" and sets `PasswordAuthentication no` unconditionally. A container adopted as the infrastructure user therefore locks itself out. Provisioning now seeds `authorized_keys` via `pct push` before bootstrap runs, removing the ordering hazard. **This failure is invisible for ~10 minutes**: SSH multiplexing (`ControlPersist=10m`) keeps serving the already-authenticated session, so the host looks reachable until the socket expires. Verify key auth with `-o ControlPath=none`.
- **Three-mode privilege model** — Monitor (Tier 1, shell, no credential beyond the container key) → Investigate (Tier 2, same read-only key, writes remediation plans, never mutates) → Operate (future, a *separate* passphrase-protected admin key, only while a human is present). Each mode is a distinct credential, not a flag on one credential, so the blast radius of the always-on box stays at read-only.
- **Tier 1 reads the journal, not the wrapper state file** (⚠️ Linux only — see the opnsense section below; FreeBSD's cron logs no job executions, so the firewall's freshness is answered from healthchecks.io instead) — the plan called for checking `enhanced_monitoring_wrapper` state-file freshness, but those live under the primary user's `0700` home and `read_agent` cannot read them (verified on cobra). `sudo journalctl -u cron` is already permitted by the existing sudoers and records every wrapper invocation, answering the same question: did this host's monitoring actually run recently?
- **Guest checks are onboot-aware** — a stopped guest is only an anomaly if it was meant to be running. CT 102 (pihole) is deliberately `onboot: 0`; comparing status against `onboot` rather than against "running" keeps it from alarming forever.
- **No Slack ping for the container's key** — `ssh_alert.sh` is a real control for the laptop key, whose use is occasional and therefore meaningful. The container sweeps all 7 hosts hourly, so alerting on it would post ~168×/day to the watched channel and anomalous use would hide inside expected traffic. The container key is authorized with `alert: false`; its accountability comes from `from=` pinning, read-only sudo, one-run revocation, and the sshd journal, which records source IP and key fingerprint persistently (`Accepted publickey ... SHA256:<fp>`).
- **ssh_alert cooldown is per sender** — the state file was a single `/tmp/read_agent_ssh_alert.last` per *host*, so any one client's traffic suppressed every other client's alert for 30 minutes. A chatty key could mask the key the control exists to watch.
- ~~**OpenCode as the Phase B runtime (not Claude Code)**~~ — *Superseded 2026-11-28 by PER-201: Tier 2 runs Claude Code on the subscription (Phase B, below). Kept for the reasoning.* Chosen for its per-tool permission system with bash glob patterns (`allow`/`ask`/`deny`), which lets an always-on box holding fleet keys be scoped to `ssh *-agent *` with `edit`/`write` denied outright. Per-agent permission profiles are native, so the future read-only investigator and privileged operator are two markdown definitions rather than new machinery. Provider-portable via `ANTHROPIC_API_KEY` today.

### opnsense is read over the API, not a shell (L-H, 2026-08-17)

- **The firewall is checked over HTTPS, never SSH** — OPNsense rewrites every non-admin account's shell to `/usr/sbin/nologin` whenever it regenerates users from `config.xml` (`auth.inc:351`), so a shell for `read_agent` is on loan and was reclaimed twice. An API key/secret needs no login shell, so there is nothing for a regeneration to take away. It also retires the CrowdSec self-ban risk class rather than backing off from it: nothing in the sweep authenticates over SSH at the gateway any more. **Two alternatives are refused and must not be reopened**: `pw usermod` (bypasses an intentional control and self-reverts) and dropping opnsense from the sweep (its own crons only report while it is well).
- **Scoped API privileges, measured not assumed** — *Lobby: Dashboard*, *Diagnostics: Routing tables*, *Diagnostics: Logs: System*, plus *System: Deny config write*. `page-all` is **not** needed on 26.1.9. ⚠️ A 403 during that measurement matched opnsense/core#9093 exactly — whose documented workaround is granting `page-all` — but was an unsaved privilege. The discriminator was that the legacy camelCase URL 403'd *too*, which that bug does not predict. **A known upstream bug matching a symptom is a hypothesis, not a diagnosis**, and workarounds for privilege bugs are privilege grants.
- **Pin the public key, not the certificate** — OPNsense serves a self-signed certificate and does **not** auto-renew it (core#4567, #7385 open), so `--cacert` guaranteed a page on its expiry date: an alert about a calendar, not about the firewall. `-k --pinnedpubkey` has no expiry cliff and still refuses a substituted certificate — measured against a purpose-built expired cert (correct pin → 200; wrong pin → curl 90; `--cacert` → curl 60). **Certificate lifecycle is the software's problem; a pre-warning was proposed and declined.** General rule: cert pinning couples an alert to a *calendar*, key pinning to an *event*.
- **A 200 and a JSON body are both required** — measured on this firewall: an unauthenticated call answers **302** (an HTML redirect to the login page, not 401), and a *wrong* credential answers **401 with a body that is itself valid JSON**. So `--location` is forbidden (with `-L` the 302 returns 200 plus a login form) and neither check alone is sufficient.
- **Freshness comes from healthchecks.io, not from the box** — the Tier 1 rule above ("read the journal") has no FreeBSD analogue: **FreeBSD's cron does not log job executions at all**, unlike Debian's which syslogs every `CMD`. Verified: the firewall's entire system log held five cron lines, all of them the service starting at boot. Answering from outside is also strictly stronger — it does not depend on the firewall being well enough to reply, nor on the container.
- **The freshness heartbeat pings unconditionally** — `heartbeat_monitoring.sh` deliberately checks nothing, because anything it checked would become a reason not to ping. The two pre-existing opnsense heartbeats are conditional (WAN reachable / DNS resolving), so reusing them would conflate "monitoring stopped" with "the thing it checks is down" — the two states a freshness check exists to separate. Same reasoning as the sweep's own dead-man's switch.
- **Three outcomes for a third-party signal, never two** — down/stale is a finding; *"we could not ask"* is **UNKNOWN**, worded to disclaim any statement about the firewall; up is silence. A healthchecks.io outage or an expired key must never render as "opnsense monitoring is dead" — the same class of lie as a silent check, pointed the other way. Read with a **read-only** key, matched by check *name* (a read-only key omits `uuid`).

### Phase B — Tier 2 investigation (built + live 2026-07-25/26)

- **A fault filed again names the issue before it, and does not inherit its plan** (2026-12-06, PER-216). The incident file outlives the issue by 30 days, so a key that came back got the closed issue's plan posted as news, with no link to that issue or its builder fix (PER-150→171, PER-212→214→PR #54). The filer now records every issue a key has had (`keys/<key>`, local, like `posted/`). A new issue gets one comment naming the previous one. The plan already on it is marked posted, so only a newer plan is posted. A builder fix merged there that is still failing after the grace period sets `needs/decision` naming the PR, not "the builder has opened no PR". An inherited plan alone is treated as unexplained, counted from the new issue's creation. Rejected: looking up closed issues in Linear by attachment URL. It would also link issues closed before this change, but adds a query and a schema this repo has not verified, for a record the box can keep. The same fix covers the sweep: a clean sweep leaves `.anomaly_cleared`, so a finding that returns with the same text rewrites `last_anomaly.json` and Tier 2 looks again. Before, it was compared with a snapshot nothing had cleared and skipped as "unchanged".

- **An open builder PR holds its fault issue open** (2026-12-05, PER-177). A fault absent for a day closes only if no builder PR for it is open; otherwise it waits in `In Review`, so the PR stays on the morning list, and closes on the first sweep after the PR is merged or closed. A hand-back holds it too: it is a question for Ignacio either way. Without the PR list nothing closes that run, because a missing list must not read as "no PR".

- **A builder PR says how to deploy it, derived from its paths** (2026-12-02). The PR ends with the exact command per function (hosts from the inventory, `--tags` from the role a path belongs to), "run it twice, `changed=0`", and for a fault the incident key whose absence proves the fix. Derived, not written by the model: a plausible wrong `--tags` deploys nothing and reports green. Paths no rule covers are named for a hand deploy rather than guessed at. The plan is quoted in the PR, not linked, because a Linear link closes the issue on merge.

- **One list says what needs Ignacio; everything else says up front that it does not** (2026-11-30). About 2 of ~100 `#home-alerts` messages in a week needed him (a lamp to power-cycle, a phone to check), and nothing set them apart, so none were acted on. The filer now sets one `needs/*` label per machine-raised issue from checkable facts (PR state, the plan's `Action` and Build check, how long a fault has failed unexplained), and a daily 08:30 message lists exactly those issues, or says nothing. A host-action verdict is filed as an issue too, so it reaches the list. Each investigation's post leads with the same verdict. His own backlog's `needs/*` labels are a standing attribute and stay out of the daily list. "Agent key in use" alerts were deliberately left as they are: a use he did not expect is the signal.

- **Claude Code replaces OpenCode, on the subscription, gated on what its token reaches** (2026-11-28, PER-201). One agent runtime instead of two: the workbench's builder already runs `claude -p` on a `claude setup-token` credential. Cost was not the reason ($2–15/month). OpenCode's argument, per-tool permissions with bash globs, holds for Claude Code too, and since PER-122 the boundary is the `investigator` account anyway. **The credential decided it, not the code**: the model has a shell, so it can read its own token. Forced on agent-lxc before building, as `investigator` with only the token and no `--strict-mcp-config`: no claude.ai connectors load and Claude Code cannot reach routines (RemoteTrigger's `create` would attach the account's connectors). The residual, a leak spending Ignacio's quota until revoked, was accepted; the token is the box's own so it is revoked alone. What changed in the port: rules and system prompt are **root-owned** and passed as `--settings`/`--system-prompt-file` under `--restricted`, which ignores the model's own settings files (OpenCode's config had to be writable by the model). Claude Code checks **deny before allow** wherever declared, and each part of a compound command separately, so the catch-all deny is gone and `--permission-mode dontAsk` refuses anything unlisted. The OpenCode footguns below are history. A run that hits `--max-turns` now ends `error_max_turns` and fails, where OpenCode's step cap forced a summary. Open, flagged to Ignacio: Claude Code installs into the model account's home and updates itself (the workbench's pattern), so a run could rewrite a later run's binary, and the `stable` channel has no recorded 20-day cooldown decision.

- **`deny`, never `ask`, in headless mode** — *(OpenCode era; under Claude Code, `--permission-prompts none` refuses anything that would ask.)* OpenCode's `--auto` promotes every `ask` to `allow`, and with no TTY there is nobody to prompt anyway. So anything the agent must not do is `deny` outright; `investigate.sh` never passes `--auto`. `ask` is reserved for the Phase C operator, where a human is present by construction. Verified live: a denied write auto-rejects and the file is absent.
- **Coverage is audited from what a host exists to do, not from the checks it has** (2026-10-12, PER-18) — every August fix was a check that existed and did not work. The other class, failure modes nothing watches, never surfaces from fixing checks. [`COVERAGE.md`](COVERAGE.md) holds the per-host map (failure mode → what tells you → how fast) and the ranked blanks. Reliability only: security-detection gaps would be a target list, and stay out of tracked docs.
- **Three OpenCode permission footguns, all load-bearing** — *(History since PER-201.)* (1) `bash` defaults to **allow** when no pattern matches and no `"*"` catch-all exists; omitting it leaves an open shell on a key-holding box. (2) Rules are **last-match-wins**, so `"*": "deny"` must come *first* and the specific allows after it. Reversed, everything is denied and the sweep silently dies. (3) **Every tool the config does not name is allowed** (built-in `"*": "allow"`), `read`, `grep` and `glob` included. Before PER-112 (2026-10-12) the `read` tool could open the two API credentials then in `~/.agent/` (forced on a non-secret sibling). So a top-level `"*": "deny"` comes first in `permission`, leaving bash as the only tool. The glob is a coarse filter, not the security boundary — the real constraint is the key (`from=` pinned, read-only account, one-run revocable).
- **The model runs as its own account: the filesystem is the boundary, OpenCode's rules the second layer** (2026-11-26, PER-122). OpenCode ran as `choco`, who has passwordless sudo, so one bash rule stood between the model and root, and one `read` rule between it and `/etc/agent/`. `investigate.sh` still runs as `choco` and still reads the keys. It hands each run to `investigator` through a root launcher: `sudo -n run_model.sh` → `setpriv --reuid --no-new-privs`, with `ANTHROPIC_API_KEY` passed by sudoers `env_keep`, never argv. The account holds only a copy of the read-only fleet key, its ssh_config and the OpenCode config. The config must be writable by it, because OpenCode writes a `.gitignore` and npm-installs its plugin into the config directory on every start. The time limit and the stray-process kill moved into the launcher, because only root can signal another account's processes. The pattern is copied from the workbench's `autobuilder`. Residual: `/proc` is not mounted `hidepid`, so the account can read other users' argv (TODO 5).
- **dotfiles never bootstraps into `choco` on a fleet host** (2026-11-26, PER-86). `bootstrap.sh` links `~/.scripts`, which on every fleet host is `scripts_dir` and holds the monitoring scripts; `--force` would move them aside. PER-86 is resolved by moving OpenCode's config out of `choco`'s home (above), not by making bootstrap fit.
- **The `steps` cap is a real runtime limit** — *(OpenCode; now `--max-turns`, which fails the run instead of forcing a summary.)* `agent.<name>.steps` in `opencode.json` is enforced by the runtime (forces a summary at the limit), not just prompt guidance. Set to 40 as a runaway bound.
- **Wrap the OpenCode call in a hard `timeout`** — observed: a run can finish its reasoning but the process fails to exit. Unwrapped, that hangs `investigate.sh` forever while it holds the flock, stalling *all* Tier 2 work. `timeout -k 15 600` + a stray-process sweep (safe under the flock). *(Kept for Claude Code, in `run_model.sh`; 900 s since PER-201, for the digest's 80 turns.)*
- **Config prose lives in Jinja comments, not JSON** — *(Kept for `claude_settings.json.j2`: JSON has no comments.)* OpenCode validates its config and *rejects unrecognized top-level keys*, and silently accepts junk keys inside `permission.bash` as glob patterns. A `_comment` field either breaks the file or degrades the permission block. Also: a stray apostrophe (`wrapper's`) inside a `python3 -c '...'` block closes the shell quote and aborts the whole script under dash — the authoritative check is `sh -n` **on the box**, since macOS `/bin/sh` is lenient bash.
- **Sonnet 5 for investigation, not Haiku** — *(Superseded 2026-11-28: investigations run Opus at high effort, Ignacio's call, matching the builder's; see the builder bullet above and PER-201. The daily cap went $2 → $6.)* investigations run 1–3/day, so Sonnet costs ~$0.30–0.60/mo more (noise) while being materially better at cross-host correlation and root cause — demonstrated: with the scoped-read helpers, Sonnet read the actual check script and found the exact `amixer 'Master'`-vs-`DAC` mismatch, where Haiku had reconstructed a fuzzier theory. Model is a per-agent, provider-qualified variable, so switching (incl. to an open-weight provider) is a var change, not a re-architecture.
- **Cost reality** — a healthy fleet costs ≈ the weekly digest only (~$2/mo). Tier 1 and the anomaly/Slack triggers are free when nothing is wrong; each *new* real problem is a one-off ~$0.30–0.55 and is then covered by its host's open incident until it clears. Fix a recurring alert and its cost goes to zero. The one-time backlog burst that cleared three accumulated problems ($1.32) is not the run rate.
- **Slack-alert triage is a trusted script, not an agent MCP** — the hourly sweep can't see per-service wrapper failures or HA alerts (they only reach `#home-alerts`). A Slack MCP would (a) put cost-control dedup in the model's non-deterministic hands and (b) widen the sandboxed agent's reach to slack.com with permission semantics OpenCode doesn't document. Instead `investigate.sh --slack` does the read deterministically, with dedup, a per-run cap and a daily spend cap; the agent stays SSH-only and never sees the read token. MCP is the right tool for Phase C (human-present, interactive), not for unattended cost-capped triage.
- **Tier 2 dedups by (host, subject) incident, shared across both modes — not by message text, finding set, or host alone.** On 2026-09-13 one fault (raspotify on hifipi) was billed **6× ($1.57)** overnight: the Slack watch keyed on message text, and one fault produced three texts (health check, check script, STILL FAILING reminder); anomaly mode keyed on the whole finding set, so a second host joining and leaving re-billed the first twice; neither mode saw the other's work. The subject is *what is failing*, read deterministically from the alert (check script name, named unit/service, `reachability`, else a line signature), so all three hifipi texts are `hifipi.raspotify`. **Host-only keying was built first and rejected:** it also collapsed the six runs, but withheld the plan for any *unrelated* fault on a host that already had one open. A new subject on such a host is investigated, and its prompt lists the host's open incidents so causes can still be linked. An incident stays open until unmentioned for longer than the wrapper's maximum reminder gap (`--alert-repeat-max`), so a backed-off reminder cannot read as a recovery; older than 7 days gets one fresh look. A daily spend cap is the backstop; the digest counts toward it but is never blocked. Replayed against that night: **2 runs, ≤ $0.61**. Trade-off accepted: one fault that two checks describe without a shared unit name costs a second run — bounded by the cap, where a hidden fault would not be.
- **A sender with no check script states its incident; the parser does not guess it** (2026-10-04, PER-58). On 2026-09-21 one Tado radiator was billed **2× ($1.17)**: HA's `Heating offline: Bathroom Radiator` named no host and keyed `alert-…`, and `check_ha_entities`' alert for the same entities keyed `dockassist.ha-entities` in the next poll. The HA automations that overlap that check (heating offline, smoke offline, gas `unavailable`) now append `(Host: dockassist, Subject: ha-entities)`, and an explicit `Subject:` in an alert's *title* wins over every heuristic. **Rejected: adding only the host.** `offline` matches the reachability rule, so the alert would key `dockassist.reachability` (still two runs) and be filed as dockassist itself being down. **Rejected: a device→host lookup in the parser.** It grows the heuristics and still leaves the subject wrong. Title only, because check output can print `Subject:` (openssl does). Trade-off, the same one the wrapper's alert already has: `ha-entities` is one subject per host, so a second device dropping inside the 26 h window is covered by the first device's incident. *Superseded 2026-11-28 by the per-device key below (PER-184).*
- **An HA entity incident is the device, and the check names it** (2026-11-28, PER-184). One key per check hid the 11-11 Eve door drop inside the 11-10 Shelly bulb incident. `check_ha_entities` now ends each alert line `— device: <name>` (user-given name, else HA's own, the order HA uses), and the parser keys `ha-<device>`, or `ha-<entity id>` for an entity with no device. The automations' tag names the same device through `device_attr()`, so PER-58 still holds. The check's own failures get fixed subjects (`ha-api`, `ha-device-lookup`, `ha-state-file`), never their error text. A name over 48 characters keeps its head plus a hash, because the tado serials fall past a plain cut. **Rejected: treating the check as a generic multi-check script.** That keys on each line's words, which include the state (`unavailable` vs `unknown`: two keys for one entity), give five keys for one bulb, put the lookup failure's error text in its key, and undo PER-58. **Rejected: guessing the device from the entity id in the parser.** `light.floor_lamp_new` and `sensor.shellyduobulbg3_…` are the same bulb, and only HA's registry knows it. Residual: an entity with no device, or a failed device lookup, still keys per entity, and a run takes at most `agent_slack_max_per_run` (3) new keys.
- **The agent is fully read-only; the trusted script persists its output** — rather than carve a scoped write hole into a key-holding box, the agent writes nothing anywhere. It emits the plan bounded by `===PLAN===`/`===SUMMARY===` markers on stdout; `investigate.sh` (running as the primary user, outside OpenCode's permission layer) extracts between the markers and writes the file. Bounding by explicit markers means correctness doesn't depend on the model suppressing preamble/code-fences. Consume `--format json` and keep only the final message — text mode dumps the whole ANSI-wrapped session.
- **Scoped-read helpers over filesystem ACLs** — closing the 0700-home gap (the agent couldn't read *why* a check failed) used root-owned `sudo` helpers (`agent_read`, `ha_state`) with name validation, not ACLs: `acl` isn't installed fleet-wide, and this fits the existing `read_agent` sudo pattern. Name validation (reject `/` and `..`) makes them traversal-proof, unlike a `sudo cat .../*` glob whose `*` spans `/`. Helpers are root-owned and not writable by `read_agent` — the load-bearing detail, or the account could edit what it sudo-runs. `ha_state` is GET-only against `/api/states`, so the agent reads HA entity state without the token and cannot control devices (also avoids the 401-failed-login alert an unauthenticated probe trips).
- **`flock` so Tier 2 never runs concurrently with itself** — one OpenCode run fans SSH out to all 7 hosts and leaves a short-lived server; two or three at once saturate the 1-CPU/2GB box until sshd can't schedule a login (learned the hard way). The anomaly, Slack, and digest modes share one lock, so they serialize.
- **Mullvad relay health is an alert on change, and fixed by hand** (2026-09-14) — agent-lxc polls Mullvad's public relay API for the relays OPNsense's WireGuard peers use and alerts `#home-alerts` only when one goes inactive, drops out of the list or recovers (weekly reminders to `#home-logging`; never a failing check). **No OPNsense API privilege for gateway state:** every privilege that exposes it also grants write access (*System: Gateways*) or service control (*VPN: WireGuard: Status*), and healthchecks already watches reachability — do not re-propose it. Peer replacement stays manual ([runbook](NETWORK.md#replacing-a-mullvad-peer-runbook)): an automated swap on the internet single point of failure that picks wrong takes VLAN 40/80 offline, and Mullvad never states whether an inactive relay is in maintenance or retired.
