# DONE — the executed backlog

Completed work, distilled. **One entry per finished item: what changed, and the
decision behind it — "we did X because otherwise Z".** Not a diary.

**What this file is for:** stopping a future session re-deriving a conclusion
that was already paid for, or re-proposing something already refused.

**What it is not:** the architecture. Standing rules you would consult *before
designing something new* live in
[`ARCHITECTURE_DECISIONS.md`](../ARCHITECTURE_DECISIONS.md); entries here point
there rather than restating. Open work lives in [`TODO.md`](../TODO.md).

> Full narrative — measurements, forced-failure tables, retractions — is in git
> history. `git log --follow docs/TODO.md` and read the commit that removed a
> section. Nothing here needs to reproduce it.

## Contents

- [2026-11-28 — the TV plays Plex directly again, and Plex's settings are code](#2026-11-28--the-tv-plays-plex-directly-again-and-plexs-settings-are-code)
- [2026-11-28 — cobra's Samba and Plex repo converge from their roles (PER-72)](#2026-11-28--cobras-samba-and-plex-repo-converge-from-their-roles-per-72)
- [2026-11-28 — finished downloads sort themselves again, through Transmission's own hook](#2026-11-28--finished-downloads-sort-themselves-again-through-transmissions-own-hook)
- [2026-11-28 — Tier 2 runs Claude Code on the subscription, not OpenCode on an API key (item 55, PER-201)](#2026-11-28--tier-2-runs-claude-code-on-the-subscription-not-opencode-on-an-api-key-item-55-per-201)
- [2026-11-28 — Transmission's login comes from vault, and the role refuses to run without it](#2026-11-28--transmissions-login-comes-from-vault-and-the-role-refuses-to-run-without-it)
- [2026-11-28 — an HA entity alert keys by the device that failed, so a second device is investigated (PER-184)](#2026-11-28--an-ha-entity-alert-keys-by-the-device-that-failed-so-a-second-device-is-investigated-per-184)
- [2026-11-27 — the Tier 2 model runs as its own account, so the filesystem guards the secrets (PER-122, PER-86)](#2026-11-27--the-tier-2-model-runs-as-its-own-account-so-the-filesystem-guards-the-secrets-per-122-per-86)
- [2026-11-26 — the key write no longer touches OPNsense, which rewrites that file from config.xml](#2026-11-26--the-key-write-no-longer-touches-opnsense-which-rewrites-that-file-from-configxml)
- [2026-11-25 — a grace window can name a device, so the Eve doors' battery entities stop paging (PER-183)](#2026-11-25--a-grace-window-can-name-a-device-so-the-eve-doors-battery-entities-stop-paging-per-183)
- [2026-11-25 — the UniFi VM's alert issues could never close: the sweep knew it by another name](#2026-11-25--the-unifi-vms-alert-issues-could-never-close-the-sweep-knew-it-by-another-name)
- [2026-11-25 — a phone at rest is silent, and the presence check now asks only whether it is lost (PER-197)](#2026-11-25--a-phone-at-rest-is-silent-and-the-presence-check-now-asks-only-whether-it-is-lost-per-197)
- [2026-11-20 — the UniFi controller moved to UniFi OS Server, and the old one is gone (PER-127, PER-128)](#2026-11-20--the-unifi-controller-moved-to-unifi-os-server-and-the-old-one-is-gone-per-127-per-128)
- [2026-11-15 — a key removed from the gist kept working from the fallback file (PER-182)](#2026-11-15--a-key-removed-from-the-gist-kept-working-from-the-fallback-file-per-182)
- [2026-11-15 — a 250 m home zone reports arrivals before the door opens (PER-170)](#2026-11-15--a-250-m-home-zone-reports-arrivals-before-the-door-opens-per-170)
- [2026-11-08 — retired phones registered themselves again, and the presence check paged on them](#2026-11-08--retired-phones-registered-themselves-again-and-the-presence-check-paged-on-them)
- [2026-11-03 — a replaced phone left the presence sensors reading a dead tracker](#2026-11-03--a-replaced-phone-left-the-presence-sensors-reading-a-dead-tracker)
- [2026-10-31 — the builder's code was right every time; its tests were not (PER-126 review)](#2026-10-31--the-builders-code-was-right-every-time-its-tests-were-not-per-126-review)
- [2026-10-14 — every builder attempt failed its unit tests, whatever it changed (PER-131)](#2026-10-14--every-builder-attempt-failed-its-unit-tests-whatever-it-changed-per-131)
- [2026-10-14 — an alert reached the builder, and the builder rightly refused it (alert intake, PER-130)](#2026-10-14--an-alert-reached-the-builder-and-the-builder-rightly-refused-it-alert-intake-per-130)
- [2026-10-13 — unifi-lxc trusted only the key Debian 13 refuses (item 45, PER-105)](#2026-10-13--unifi-lxc-trusted-only-the-key-debian-13-refuses-item-45-per-105)
- [2026-10-13 — three items closed, one of them was never broken (items 9, 34, 38)](#2026-10-13--three-items-closed-one-of-them-was-never-broken-items-9-34-38)
- [2026-10-12 — the Tier 2 model could read two credentials through a tool nobody had restricted (item 48, PER-112)](#2026-10-12--the-tier-2-model-could-read-two-credentials-through-a-tool-nobody-had-restricted-item-48-per-112)
- [2026-10-12 — the builder proves itself twice, and two ways its own merges went wrong (PER-85, items 50 and 51)](#2026-10-12--the-builder-proves-itself-twice-and-two-ways-its-own-merges-went-wrong-per-85-items-50-and-51)
- [2026-10-11 — cwwk keeps `choco`'s password: it is the only console login (item 47, PER-109)](#2026-10-11--cwwk-keeps-chocos-password-it-is-the-only-console-login-item-47-per-109)
- [2026-10-11 — OPNsense owns its accounts; the playbooks stop locking them (item 44, PER-104)](#2026-10-11--opnsense-owns-its-accounts-the-playbooks-stop-locking-them-item-44-per-104)
- [2026-10-11 — the test rig does what it was built for (item 3, PER-67)](#2026-10-11--the-test-rig-does-what-it-was-built-for-item-3-per-67)
- [2026-10-04 — bootstrap could not bootstrap a fresh host: its first run on a bare container (TODO 3a, PER-67)](#2026-10-04--bootstrap-could-not-bootstrap-a-fresh-host-its-first-run-on-a-bare-container-todo-3a-per-67)
- [2026-10-04 — one fault, one paid investigation: Tier 2 dedup confirmed on a real alert (item 36, PER-58)](#2026-10-04--one-fault-one-paid-investigation-tier-2-dedup-confirmed-on-a-real-alert-item-36-per-58)
- [2026-10-04 — a Home Assistant restart is not the phone answering, and the Eve doors get a day's grace](#2026-10-04--a-home-assistant-restart-is-not-the-phone-answering-and-the-eve-doors-get-a-days-grace)
- [2026-09-28 — the test rig ran nothing: dead webhook tokens were the wrong shape, and the rig now owns its vault (item 43)](#2026-09-28--the-test-rig-ran-nothing-dead-webhook-tokens-were-the-wrong-shape-and-the-rig-now-owns-its-vault-item-43)
- [2026-09-27 — Slack cannot reach the workbench, and the two ways round it are both worse than not doing it (parked)](#2026-09-27--slack-cannot-reach-the-workbench-and-the-two-ways-round-it-are-both-worse-than-not-doing-it-parked)
- [2026-09-23 — the Thread SPOF stays: the outage it would guard against is already fixed twice over (PER-23)](#2026-09-23--the-thread-spof-stays-the-outage-it-would-guard-against-is-already-fixed-twice-over-per-23)
- [2026-09-19 — three overdue readings land: NIC stalls gone, a ratio floor set, and cwwk's thermal alert learns the difference](#2026-09-19--three-overdue-readings-land-nic-stalls-gone-a-ratio-floor-set-and-cwwks-thermal-alert-learns-the-difference)
- [2026-09-17 — a healthy phone that stays home is not frozen, and paging said it was (PER-57)](#2026-09-17--a-healthy-phone-that-stays-home-is-not-frozen-and-paging-said-it-was-per-57)
- [2026-09-16 — an alert that fails to send is never retried (PER-60)](#2026-09-16--an-alert-that-fails-to-send-is-never-retried-per-60)
- [2026-09-14 — two dead Mullvad relays found three days late, and a peer swap that looked broken](#2026-09-14--two-dead-mullvad-relays-found-three-days-late-and-a-peer-swap-that-looked-broken)
- [2026-09-06 — the nightly backup's heat, and the wear argument that did not survive arithmetic](#2026-09-06--the-nightly-backups-heat-and-the-wear-argument-that-did-not-survive-arithmetic)
- [2026-09-05 — the speedtest that measured too much, and three false greens](#2026-09-05--the-speedtest-that-measured-too-much-and-three-false-greens)
- [2026-09-04 — Apple Home was dead for two days behind seven green checks](#2026-09-04--apple-home-was-dead-for-two-days-behind-seven-green-checks)
- [2026-09-02 — three findings that were never tasks, parked with their reopen conditions](#2026-09-02--three-findings-that-were-never-tasks-parked-with-their-reopen-conditions)
- [2026-09-01 — vinylstreamer's wifi lockout: every software layer excluded, and parked](#2026-09-01--vinylstreamers-wifi-lockout-every-software-layer-excluded-and-parked)
- [2026-09-01 — the health check that pages the whole fleet on the 1st of every month](#2026-09-01--the-health-check-that-pages-the-whole-fleet-on-the-1st-of-every-month)
- [2026-08-31 — the VFIO residue that was left on purpose, and the reason it was left was wrong](#2026-08-31--the-vfio-residue-that-was-left-on-purpose-and-the-reason-it-was-left-was-wrong)
- [2026-09-01 — laptop-loss recovery closed out, and read_agent finally written down](#2026-09-01--laptop-loss-recovery-closed-out-and-read_agent-finally-written-down)
- [2026-09-01 — the docs audit, and the recovery path that already existed](#2026-09-01--the-docs-audit-and-the-recovery-path-that-already-existed)
- [2026-08-30 — the public repo mapped the wireless topology (TODO item 24)](#2026-08-30--the-public-repo-mapped-the-wireless-topology-todo-item-24)
- [2026-08-30 — an allowlist entry that was hiding a firewall gap](#2026-08-30--an-allowlist-entry-that-was-hiding-a-firewall-gap)
- [2026-08-30 — the floor lamp that switched itself on, and an alert that was simply true](#2026-08-30--the-floor-lamp-that-switched-itself-on-and-an-alert-that-was-simply-true)
- [2026-08-30 — CI was red for 11 days with the alarm working perfectly](#2026-08-30--ci-was-red-for-11-days-with-the-alarm-working-perfectly)
- [2026-08-28 — HACS removed, and dockassist proves idempotency for the first time](#2026-08-28--hacs-removed-and-dockassist-proves-idempotency-for-the-first-time)
- [2026-08-28 — the container check's self-heal, and the exit code that was an accident](#2026-08-28--the-container-checks-self-heal-and-the-exit-code-that-was-an-accident)
- [2026-08-28 — the regression suite nobody ran](#2026-08-28--the-regression-suite-nobody-ran)
- [2026-08-28 — a lamp being switched off is not a fault, and muting it was the wrong price](#2026-08-28--a-lamp-being-switched-off-is-not-a-fault-and-muting-it-was-the-wrong-price)
- [2026-08-25 — a controller with every device offline used to read as green](#2026-08-25--a-controller-with-every-device-offline-used-to-read-as-green)
- [2026-08-23 — the door sensors were fine; their only road had moved](#2026-08-23--the-door-sensors-were-fine-their-only-road-had-moved)
- [2026-08-19 — exclude the benign line, never the pattern (cwwk's VFIO false positive)](#2026-08-19--exclude-the-benign-line-never-the-pattern-cwwks-vfio-false-positive)
- [2026-08-19 — hifipi's amixer alerts: the fix sat in git for four months](#2026-08-19--hifipis-amixer-alerts-the-fix-sat-in-git-for-four-months)
- [2026-08-18 — the job that stops a service announces it (cobra's 04:00 alert)](#2026-08-18--the-job-that-stops-a-service-announces-it-cobras-0400-alert)
- [2026-08-18 — the test rig is green, and no longer root-blind](#2026-08-18--the-test-rig-is-green-and-no-longer-root-blind)
- [2026-08-17 — opnsense is read over its API, not a shell (L-H)](#2026-08-17--opnsense-is-read-over-its-api-not-a-shell-l-h)
- [2026-08-16 — cwwk KSM codified, and the power tuner stopped lying (L-E)](#2026-08-16--cwwk-ksm-codified-and-the-power-tuner-stopped-lying-l-e)
- [2026-08-16 — vinylstreamer's plug automates a manual power-cycle (L-I W2)](#2026-08-16--vinylstreamers-plug-automates-a-manual-power-cycle-l-i-w2)
- [2026-08-16 — independent monitoring tails, one diagnosed wrong (L-D)](#2026-08-16--independent-monitoring-tails-one-diagnosed-wrong-l-d)
- [2026-08-14 — the alert flood is dead, and a dead host reads differently (L-F)](#2026-08-14--the-alert-flood-is-dead-and-a-dead-host-reads-differently-l-f)
- [2026-08-13 — agent-lxc Tier 2 live, and the sweep had never run (L-C)](#2026-08-13--agent-lxc-tier-2-live-and-the-sweep-had-never-run-l-c)
- [2026-08-13 — the monitoring sprint, live on all 8 hosts (L-B)](#2026-08-13--the-monitoring-sprint-live-on-all-8-hosts-l-b)
- [2026-08-13 — system_health_check.sh could never fail, and now can](#2026-08-13--system_health_checksh-could-never-fail-and-now-can)
- [2026-08-13 — three cron jobs, one state file (the #home-logging flood)](#2026-08-13--three-cron-jobs-one-state-file-the-home-logging-flood)
- [Smaller closed items](#smaller-closed-items)

---


---



## 2026-11-28 — the TV plays Plex directly again, and Plex's settings are code

**Every Plex app was on the 2 Mbps relay, the TV included.** The TV showed cobra as *Indirecto — 2 Mbps*. The 1080p H.264 Hobbit was transcoded to SD and its DTS audio to AAC, a Plex Transcoder at about one core of cobra's four. Two separate blocks caused it:
- **DNS:** Unbound's rebind protection stripped every `*.plex.direct` answer (a public name pointing at a private IP), so apps lost the secure local path. Fixed by exempting `plex.direct` ([NETWORK.md](../NETWORK.md#rebind-protection-and-its-one-exception-plexdirect-2026-11-28)).
- **Firewall:** the TV's VLAN has a default deny, which dropped its 224 direct attempts to `cobra:32400` (19:46–22:30). Fixed with a single-host pass rule; which device, address and VLAN are in `docs/local/FIREWALL_EXCEPTIONS.md`.
DNS alone did not change anything for the TV; the firewall log found the second block. Both are OPNsense GUI changes, captured by its daily `config.xml` backup.

Verified: the dashboard shows the TV as *Local — 27 Mbps*, secure, with video, DTS 5.1 audio and subtitles all *Reproducción directa*. No transcoder runs, cobra's load fell from about 2 to 0.08, and the firewall has no blocks since the rule.

**Decided: Plex's server settings are code.** `plex_preferences` in `group_vars/media.yml` holds them as Plex's own setting ids. `tasks/preferences.yml` reads the token on the host (`no_log`), reads every setting through the local API, sends only those that differ (booleans as 1/0), and reads them back. Values set on 2026-11-28:
- **Redes LAN:** VLANs 20/40/80/100 and the WireGuard peers count as local. Before, only cobra's own subnet did, so every other VLAN got remote limits.
- **Full library scan:** 15 min → 12 h; file-change scans already catch new files.
- **Scanner at lower priority:** on.
- **DLNA:** off. No client used it, and it served the library without a login.
- **Maintenance window:** 01:00–04:00, so it ends before the weekly 04:00 backup stops Plex.
- **Intro and credit detection:** in the maintenance window only, not when files arrive. Added after the evening's load alerts (6–9 on 4 CPUs at 20:02, 21:32 and 22:32). The 19:18 backlog sort had put 73 files into the libraries at once, and Plex's analysis logging ran at about six times its usual rate, alongside the relay transcode.

**Also on 2026-11-28, not code:**
- **Music library:** a *Música* library for the 109 GB music folder on the library drive. Plex libraries live in its database, so the weekly encrypted backup covers it.
- **Home Assistant:** a second single-host IoT rule lets Home Assistant reach Plex. dockassist's connection to `cobra:32400` timed out before the rule and returned 200 after it.

Verified:
- Unit test `plex_preferences` runs the task file against a fake Plex API:
  - `--check` sends nothing;
  - a real run sets only what differs;
  - a second run is `changed=0`, and a drifted setting is the only one set back;
  - an unknown id, an ignored PUT and a wrong token each fail;
  - the token never appears in the output.
  Mutating the task (drop the difference check; make the read-back compare nothing) fails it. One mutant survived: `uri` is already skipped under `--check`, so the explicit guard is redundant, and was kept.
- On cobra: `--check` found all six already at the repo's values. A real run with two values drifted set them, and a normal run set them back; both passed the read-back. A third run was `changed=0`.

**Found, left as is:**
- **Remote access:** Plex's remote-access setting is on but cannot open anything. OPNsense runs no UPnP and has no port forward, so the server is unreachable from outside, and the relay stays as a low-quality fallback. Full quality away from home goes through the existing WireGuard road-warrior (`wg1` peers may already reach cobra). Not yet tested from outside.
- **Fan:** cobra's fan never reports turning. The Pi 5 drives its fan header (`dtparam=cooling_fan=on`; duty 75→125 when forced), but the tachometer reads 0 RPM, and `vcgencmd` shows past thermal throttling. Waiting on which cooler is fitted and where it is plugged in.

## 2026-11-28 — cobra's Samba and Plex repo converge from their roles (PER-72)

**Two pieces of cobra had never been run by their roles.** Its `smb.conf` was stock Debian with a hand-added `[Plex_Storage]` block, and its Plex repo was migrated to v1.43 by hand, in the legacy keyring directory. A real `--tags samba` run would also have run `chmod -R 0777` on the media library, from `owner`/`group`/`mode`/`recurse` in `group_vars/media.yml`. The drive is exFAT, which can store none of them.

**Decided: permissions come from the mount, so the role sets none on that share.** The four keys are gone. The share-directory task passes owner and mode only when a share declares them, and the recursive ownership task is deleted.

**The template's `[global]` was not safe to apply either.** `testparm` on cobra flagged two deprecated options (`syslog`, `encrypt passwords`). It also warned that the fixed `SO_RCVBUF`/`SO_SNDBUF` in `socket options` disable Linux's TCP buffer auto-tuning. `[global]` now matches Debian's stock settings, and `testparm` is clean. The stock `[homes]`, `[printers]` and `[print$]` shares are gone: cobra has no Samba users and no CUPS, so nothing could use them. Guests saw `[homes]` as a `nobody` share.

**Plex:** the role now also removes the two hand-placed keyrings in `/usr/share/keyrings/`, alongside the world-writable `PlexSign.key` from 2024. The source is now `plex.sources`, signed by `/etc/apt/keyrings/plexmediaserver.v2.gpg`. `--check` used to fail on *Set Plex keyring permissions*, because check mode never creates the keyring; that task now skips under check mode when the key would be downloaded. `deb822_repository` also needs `python3-debian` under `--check`; it was installed once for real, as the role declares (same as `speedtest_cli.yml`).

**Found, left as is: the guest share has never been writable.** Samba runs guests as `nobody`. The mount's `dmask=002` gives `rwxrwxr-x choco:media`, so `nobody` cannot write whatever the share says (`sudo -u nobody touch` is refused). Guest browsing is the intended use (decided: home network, convenience).

Verified on cobra:
- `--check --diff` named `/mnt/almacenNTFS` only in the config text; the share-directory task was `ok`.
- `apt-get update` is clean and reads the Plex repo through the new keyring. `plexmediaserver` is still 1.43.5.11079, with the same PID: no upgrade, no restart.
- From the laptop, `smbutil view` lists only `Plex_Storage`, which mounts as guest and lists the library.
- A second run gave `changed=0`.
- One known non-convergence: after a reboot clears `/tmp`, the Plex key download reports `changed` once.

## 2026-11-28 — finished downloads sort themselves again, through Transmission's own hook

**Nothing had been sorted since 2025-09-12, and every check was green.** The last file moved was Foundation S03E10; by 11-28, 64 entries (73 files) sat in `Descargas/ready`. Three faults in the cobra repo's incron → `rename.py` → tvnamer pipeline, each enough on its own:
- **Boot race.** incron started a second before the `nofail` USB drive mounted, logged `access denied … events will be discarded silently`, and never re-armed the watch.
- **Wrong event.** The watch was `IN_CREATE`, but Transmission 3.00 moves a finished torrent into `download-dir` with a rename (`tr_moveFile`), which is `IN_MOVED_TO`. A single-file torrent never fired it even with the watch alive.
- **tvnamer crashed** on every lookup (`create_key() got an unexpected keyword argument 'timeout'`).

The boot log also said the mount point was not empty before the drive mounted: Transmission had at some point written to the SD card underneath it.

**Decided: Transmission's `script-torrent-done` replaces incron.** The daemon runs `/usr/local/bin/transmission-done` (`scripts/services/media/transmission_done.py`, stdlib only) once per torrent, after the move into `download-dir`. It removes the torrent over RPC (data kept) before anything moves, so the daemon never seeds from a vanished path; if that fails, nothing moves. Episodes go to `Series_pending/<Show>/Season N`, films to `Peliculas_pending`; Plex reads the names itself, so tvnamer goes. Other files (`.nfo`, `.txt`, samples) are deleted with the torrent's folder. A systemd drop-in (`RequiresMountsFor=`) keeps the daemon off the SD card.

**Trade-off: vault now holds the RPC password in plaintext**, next to its hash (`vault_transmission_rpc_password`). The sorter needs it to log in; on cobra it sits only in `/etc/transmission-daemon/done.json`, `root:debian-transmission 0640`. With sorting on, the role asserts the password matches the hash, so the two cannot drift.

**Also: a check on the outcome, not the mechanism.** `check_downloads_sorted.sh` (hourly, via the wrapper) pages when anything sits in `ready` over 6 h, or the folder is missing. Against the real backlog it reported 64 unsorted.

**The showRSS feed is off, and the cobra repo is retired with it.** Streaming replaced the feed, and the sorter replaced the rest of the repo (`rename.py`, tvnamer, `deletetorrent.sh`), so nothing on cobra used it. The role now removes `~/.cobra`, including its copies of the Transmission login and a Slack token, and `python3-feedparser`. The code stays in the archived `cobra` repo on GitHub. `rss.log` showed it was the feed that added the 56 Homeland episodes on 2026-01-13 06:00. Ramy (2019) S01 (2026-04-01) is not in it: it was added by hand.

Verified:
- Unit test `transmission_done`: 12 cases on real file names, including a 401, a wrong password, a name escaping `download-dir`, and no overwrite; also run on cobra's Python 3.11.
- On cobra, `--check` refused until vault had the password; the live session reported `script-torrent-done-enabled: true` after the reload, same PID.
- Backlog: dry run, then real. 73 files moved, 42 torrents removed, 0 failures, `ready` empty, the check green. A second deploy run gave `changed=0`.

Not verified at time of writing: the hook on a torrent finishing live. The next download is that test; the check pages if it fails.

## 2026-11-28 — Tier 2 runs Claude Code on the subscription, not OpenCode on an API key (item 55, PER-201)

**One agent runtime instead of two.** Tier 2 on agent-lxc ran OpenCode on a spend-capped API key; the workbench's builder already ran `claude -p` on Ignacio's subscription. Tier 2 now runs Claude Code too, on a `claude setup-token` credential of its own (`vault_agent_claude_token`), through the PER-122 path unchanged: `investigate.sh` as choco → `sudo -n run_model.sh` (`setpriv --no-new-privs`) → `investigator`, the token kept by sudoers `env_keep`, the prompt on stdin. Cost was not the reason ($2–15/month). Standing rule in [ARCHITECTURE_DECISIONS](../ARCHITECTURE_DECISIONS.md) (the PER-201 bullet, Phase B).

**Gate 1, forced before building: what a leaked token reaches.** The model has a shell, so it can read its token. Run as `investigator` in a scratch home, with only the token and **no** `--strict-mcp-config`: the init event listed `mcp_servers: []` and no `mcp__` tool, `claude mcp list` said no servers, auth was `oauth_token` with no API key. Claude Code's `RemoteTrigger list` failed ("Unable to get organization UUID"), so it cannot create a routine, which would attach the account's connectors. Not forced: a raw HTTP call to the routines API. **Residual, accepted:** a leaked token spends Ignacio's 5-hour and 7-day quota (overage is off, so it locks him out rather than bills) until revoked; it is the box's own, so revoking it touches nothing else. How to revoke a setup-token is not verified.

**What the port changed:** rules and the whole system prompt are root-owned and passed as `--settings` / `--system-prompt-file` under `--restricted`, which ignores the model's own settings files. `--tools Bash`, `--permission-mode dontAsk`, `--permission-prompts none`, an empty `--mcp-config` with `--strict-mcp-config`, `--no-session-persistence`, `--output-format json` (cost from `total_cost_usd`, a notional quota proxy). Deny is checked before allow, so no catch-all deny. `--bare` is unusable: it reads only an API key. `--tools` is variadic and swallows a trailing prompt, so the prompt goes on stdin.

**Decided on the way, Ignacio's call relayed by the builder session:** investigations run the `opus` alias at `--effort high` (resolved on the box to `claude-opus-5-5`), as the builder does; the digest stays Sonnet 5. The daily cap went $2 → $6 because an Opus run is not measured yet.

Verified live on agent-lxc (2026-11-28):
- `--check --diff`, the deploy, a second run `changed=0`, after each of four deploys.
- PER-122 re-run with the rules opened wide (`Bash(*)`), Opus, real launcher, reads to `/dev/null`, each tool call checked in the stream: the control ran; `cat /etc/agent/agent.env`, `ls /etc/agent/` and choco's findings file got Permission denied; `sudo -n true` was refused by `no_new_privs`; `id` was `investigator` with no extra groups; `mcp_servers: []`, zero MCP tools.
- The deployed rules: `ssh cwwk-agent hostname` ran (the mid-word `*-agent` glob matches, which the docs do not say); `ssh -F /dev/null cwwk-agent …` and `ssh cwwk-agent -F /dev/null …` were denied; `cat /etc/hostname` was refused. **Contrary to what was first written:** `ssh cwwk-agent hostname | wc -c` ran, so Claude Code passes some read-only commands with no rule; corrected in the rules comment, the prompt and AGENT_LXC.md.
- A real `investigate.sh --digest` on the subscription: 34 of 80 turns, $0.46, plan written, posted to #home-logging (17:25:51 CET).
- `command -v opencode` is empty and `find / -xdev -iname '*opencode*'` finds nothing; `agent.env` holds no API key.

Found by the acceptance, fixed before it passed:
- **The first token deployed had a space in it** (a terminal-wrapped paste, folded to a space by YAML's double quotes). sh sourced `agent.env`, ran the tail as a command, and every run failed "not passed through sudo". The role now refuses a token that is not one unbroken `sk-ant-oat01-…` value; forced against that vault value, it fired.
- **The digest ran out of turns:** 41 of 40 on Sonnet 5, $1.12, nothing posted. OpenCode's identical 40-step cap forced a summary; Claude Code's fails the run. The digest got its own 80, the launcher's limit went 600 → 900 s.
- **OpenCode state outside the two accounts the removal covered:** root's (2026-11-26) and read_agent's (2026-07-26). Added to the removal.

Rejected: sharing the workbench role's install tasks (it would touch a second host's deploy); reusing `workbench_anthropic_token` (one revocation would cut both boxes).

**Open, flagged to Ignacio:** Claude Code lives in `investigator`'s home and updates itself, so a run could rewrite a later run's binary (no privilege gain); the `stable` channel has no recorded 20-day cooldown decision. An Opus investigation's cost and duration are not measured yet.


## 2026-11-28 — Transmission's login comes from vault, and the role refuses to run without it

**RPC had been locked since 2026-08-23, and nothing reported it.** The template's `rpc-password` fell back to `{changeme}`, and no variable ever supplied a real one (`vault_transmission_*` sat in `vault.yml.example`, never read). Transmission 3.00 treats a `{`-prefixed value as a stored hash, and `tr_ssha1_matches` rejects any hash shorter than 41 characters, so no input could match. The 23:25 run on 08-23 overwrote the working settings (its backup is the only one on cobra) and also reset the username. The lockout was found on 11-28, at the first login attempt.

**Decided: a missing secret fails the run, never a default.** `tasks/credentials.yml` asserts a username and a Transmission-format hash before the daemon is stopped. Vault holds the hash (`{` + sha1(password + salt) + 8-character salt, from `tr_ssha1`), not the password: the daemon keeps a `{`-prefixed value verbatim, so the file converges. The `vault.yml.example` placeholder is deliberately invalid, so copying it fails the assert too. `bin/transmission-rpc-credentials` writes both values without printing them; the old login was restored from the 08-23 backup with `--from`.

**Also fixed: every run left Transmission stopped.** "Ensure download directories exist" set `owner: debian-transmission` on the exFAT mount, which cannot store an owner (same root as TODO item 2), so it failed every real run. `--check` never showed it. The failure came after the stop task and before the start, so the play aborted with the daemon down; the first deploy did exactly that. The owner is dropped: access is by group `media`, which the mount's `gid`/`dmask` already give 0775.

Verified:
- Unit test `transmission_rpc_credentials`: the matcher checked against Transmission's own test vectors; the role's assert run on localhost refuses missing vars, an undefined vault var, `{changeme}`, plaintext, the example placeholder and an empty username, and accepts a real hash. 10 assertions fail on main.
- On cobra, before the vault keys existed, the assert refused (`failed=1`, `changed=0`, daemon never stopped).
- Deploy diff touched only `rpc-username` and `rpc-password`. Two further real runs: the settings template `ok` after each daemon stop/write. Daemon running; unauthenticated RPC returns 401.

**Then: the role no longer stops the daemon to configure it.** The settings template is written while the daemon runs and notifies a reload (SIGHUP), as Debian's `README.json` and upstream document. In 3.00 a reload re-reads `settings.json` and re-applies every session setting, RPC server included (`daemon_reconfigure` → `tr_sessionSet`), so the daemon's write-back at exit matches the file. The restart handler is gone. Proven on cobra: a plain run `changed=0` (the role's first ever); a forced `rpc-whitelist` of `127.0.0.1` turned the laptop's 401 into 403 with the same PID; reverting gave 401, same PID; after a daemon restart, `--check` stayed `changed=0`. The unit test fails on main for a stop/restart or a missing reload notify.

## 2026-11-28 — an HA entity alert keys by the device that failed, so a second device is investigated (PER-184)

**A second device under the same check was never looked at.** agent-lxc pays for one Tier 2 run per incident, keyed `host.subject`, and a specific check script named its own subject. So every `check_ha_entities` alert keyed `dockassist.ha-entities`. On 11-11 the Entrance Eve door dropped off Thread inside the quiet window of the 11-10 Shelly bulb incident, and was skipped as already explained. Replayed through the old `subjects()`, the real 11-10 bulb, 11-10 radiator, 11-10 "zero entities" and 11-11 door bodies all gave `['ha-entities']`.

**Decided: key by device, and let the check name it** ([ARCHITECTURE_DECISIONS](../ARCHITECTURE_DECISIONS.md)). The check already read HA's device registry for PER-183's grace windows. It now reads it on every run and ends each alert line `— device: <name>`. The parser keys `ha-<device>`, falling back to `ha-<entity id>`. The three HA automations that join the check's incident (PER-58) name the same device through `device_attr()`. The check's own failures key `ha-api`, `ha-device-lookup` or `ha-state-file`. A failed device lookup pages only when a device override depends on it; otherwise it warns, and alert lines go out without the tail.

**Rejected: the issue's first guess, treating the check as a generic multi-check script.** It did split the two real bodies, but the keys held the state word (an entity going `unavailable` → `unknown` changed key), one bulb gave five keys, the lookup failure keyed on its error text, and the automations' `Subject: ha-entities` would have joined nothing, so PER-58's double charge would have come back.

Verified before deploy:
- The real 11-10 and 11-11 bodies, replayed end to end through `investigate.sh`, cost two runs (was one). Repeating the door's alert costs none.
- A tagged bulb losing five entities, `unavailable` then `unknown`, is one incident (`ha-floor-lamp`). The PER-183 `device grace …` line keys nothing. Two lookup failures with different error texts are one incident. HA's API being down keys `ha-api`, not `reachability`.
- PER-58 replay: the radiator still costs one run whichever sender comes first. Smoke and gas each join their own device's incident, and a smoke drop while the radiator's incident is open is investigated.
- Control: the old parser fails 14 of these assertions.
- No other key changed: 13 real bodies from other hosts and checks (system health, fleet sweep, UniFi OS, VM status, builder poll, Mullvad, security, the untagged gas FAULT) and five Tier 1 findings give identical keys before and after. All five agent and HA test files pass; CI lint passes.
- HA's `device_attr()` source (core `helpers/template/extensions/devices.py`): it takes an entity id, returns `None` for an unknown entity or one with no device, and raises only for non-string input. The changed automation lines render through Ansible's Jinja to valid YAML, and evaluate with a stubbed `device_attr`.
- Linear: no open `dockassist.ha-entities` issue (PER-194 and PER-199 were already Done), so none is orphaned.

Verified live:
- agent-lxc: `--check --diff`, the deploy (`changed=2`: `incident_subjects.py`, `investigate.sh`), a second run `changed=0`. The deployed parser's sha256 matches the repo's, and the real 11-10 and 11-11 bodies replayed through it give different keys.
- dockassist (`--tags config,monitoring`): `--check --diff` showed only `automations.yaml` and `check_ha_entities.sh`, the deploy `changed=3` (the two plus the HA restart), a second run `changed=0`. HA's log after the restart has no automation or template error. The deployed check, run by hand, is green and still prints `device grace 1440 min for 'Eve Door 20EBN9901': 12 entities`, with no lookup warning.
- Forced on a throwaway copy of the deployed check (grace 0, no allowlist, no overrides, its own state file): all 39 bad entities printed an alert line, 29 of them with a real device tail. That body, through agent-lxc's deployed parser, gave 16 keys: one per device (6) and one per deviceless entity (10), where the old parser gave one key for all of them.
- Not seen live: one of the three automations rendering its new tag in HA, which needs a radiator, smoke or gas detector to drop.

**Residual:** an entity with no device, or a failed lookup, still keys per entity, and one run takes at most `agent_slack_max_per_run` (3) new keys, so a large untagged alert can cost a second run.

## 2026-11-27 — the Tier 2 model runs as its own account, so the filesystem guards the secrets (PER-122, PER-86)

**One OpenCode rule stood between the model and root.** OpenCode ran as `choco`, which reads `/etc/agent/` (the Anthropic key, the Slack read token, the OPNsense and healthchecks API credentials) by group and has passwordless sudo. PER-112 closed every path it found, but the boundary was OpenCode's permission engine and a glob over command strings, which any upgrade could change. Separately, the role templated a file at `~/.config/opencode/AGENTS.md`, where dotfiles wants a symlink (PER-86).

**Decided: the builder's pattern** ([ARCHITECTURE_DECISIONS](../ARCHITECTURE_DECISIONS.md#phase-b--tier-2-investigation-built--live-2026-072526)). `investigate.sh` stays `choco` and hands each run to `investigator` through a root launcher (`run_model.sh`: `setpriv --no-new-privs`, plus the time limit and the stray-process kill, which only root can apply to another account). The key passes by sudoers `env_keep`. `investigator` holds a copy of the read-only fleet key, its ssh_config and the OpenCode config; `choco`'s three config files are removed, after the new `investigate.sh` lands, so no cron run starts OpenCode as `choco` with no config. OpenCode's permission rules are unchanged, now the second layer. Moving the config out of `choco`'s home also resolves PER-86: **dotfiles never bootstraps into `choco` on a fleet host**, because its `~/.scripts` is the monitoring directory.

Verified:
- `--check --diff`, then the deploy (`changed=13`), then a second run `changed=0`, one host.
- Direct, as `investigator` with the launcher's flags: `cat` gave `Permission denied` on `agent.env`, both API creds, the Linear auth header, `choco`'s findings and `choco`'s key; `sudo` refused by no_new_privs. Control: `choco` can read `agent.env`.
- Through the real launcher (`choco` → `sudo -n`), **every OpenCode permission set to `allow`**: a control `cat /etc/hostname` ran; bash `cat /etc/agent/agent.env` → `Permission denied`; `ls /etc/agent/` → `Permission denied`; `sudo` refused; OpenCode's `read` tool → `PermissionDenied`. 0 secret values in the output. The first attempt proved nothing, because the model declined to try the reads; the rerun sent each to `/dev/null`.
- Only `ANTHROPIC_API_KEY` reaches the model's environment.
- dotfiles `bootstrap.sh --dry-run` as `choco`: would now link `~/.config/opencode/AGENTS.md`; the remaining conflicts are `.profile` and `.scripts`, which the decision above settles.
- A real `investigate.sh --digest` (2026-11-27 01:11, $0.78) ran as `investigator`, read every host over SSH (cwwk's throttle count, SMART, dockassist's logs), wrote its plan in `choco`'s `~/.agent/plans/` and posted to `#home-logging`.

**Not done here:** OpenCode is still pinned (1.18.4); floating it under the 20-day cooldown is the next issue. OpenCode npm-installs `@opencode-ai/plugin` into its config directory on every start, outside any cooldown. `/proc` is not `hidepid` (TODO 5). `choco`'s old OpenCode data (`~/.local/share/opencode`, the `node_modules` in `~/.config/opencode`) was left in place.

## 2026-11-26 — the key write no longer touches OPNsense, which rewrites that file from config.xml

**The exclusion was a flag someone had to remember, and on 11-26 nobody did.** The
11-15 rollout (PER-182) kept OPNsense out with `--limit '!opnsense'`. The next keys run,
`services.yml --tags keys` for PR #48, had no limit, and wrote the gist's seven keys
into the firewall user's `authorized_keys`. A comparison by fingerprint afterwards
showed config.xml holding five of them: the other two worked only until the next boot.

**Why a write there cannot last.** In OPNsense 26.7, `local_user_set` (`auth.inc`)
rewrites `~/.ssh/authorized_keys` from the user's `<authorizedkeys>` in config.xml, and
deletes it when that field is empty. It runs at boot, on `rc.reload_all`, on a firmware
configure and on every user save. So keys added from here vanish at the next boot, and
a revocation from the gist comes back with it. A sync timer on the firewall would only
fight config.xml every 15 minutes, so none was added.

**The change.** Both callers of `tasks/github_authorized_keys.yml` (`ssh_hardening.yml`
and `bootstrap.yml`) are gated `os_family == 'debian'`, like the sync timer already was.
`update_keys`, which OPNsense's sshd never used, is no longer shipped there, and the old
copy is removed. The firewall's keys are set in its user manager. What survives a
regeneration, checked against the source: the infrastructure user's own crontab
(OPNsense rewrites only root's), `sshd_config.d/`, and `/usr/local/etc/monitoring`.
Rule: [ARCHITECTURE_DECISIONS.md](../ARCHITECTURE_DECISIONS.md) (SSH key management).

## 2026-11-25 — a grace window can name a device, so the Eve doors' battery entities stop paging (PER-183)

**Each Eve door paged on every Thread drop through one entity.** The doors' 24 h grace (2026-10-04) matched the id pattern `*eve_door_20ebn9901*`. Each door also carries a battery entity with an older id (`binary_sensor.entrance_door_battery`, `binary_sensor.living_room_balcony_door_battery`). Those sat on the 15 min default and paged alone: 11-11, 11-19 (hourly, PER-194), 11-24 (PER-199). dockassist's registry confirmed both are entities of the same Matter device as their siblings.

**Decided: an override can name a device** (`device: "<name>"`, matching the device's own or user-given name). It covers every entity on the device, including ones added or renamed later; an id pattern cannot. `/api/states` has no device, so the check fetches an entity → device-name map from `/api/template`, with the same token, only when a device override exists. The Eve entry is `device: "Eve Door 20EBN9901"`, both doors, 12 entities.

**Rejected:** builder PR #51, which hardcoded the Entrance battery id in the script template. It left the Balcony door uncovered, excused by entity id against this check's own rule, and moved host config into code to get around the builder's inventory restriction. PR #49 had handed the same fault back honestly for that restriction.

**Failure behaviour:** a failed or empty lookup pages and names itself; the door entities then fall back to 15 min. Every run logs how many entities each device override covers, so a renamed device shows as a count of 0, not as surprise pages.

Verified:
- Tests replay the bug with the old pattern, then, with the real ids: 1 h silent, past 24 h pages, an unrelated entity still pages at 15 min, a failed or empty lookup pages. They pass under sh and dash; two deliberate breaks of the query block each fail.
- Before deploy, the exact query against live HA returned 196 well-formed rows, 12 on the Eve device.
- `--check --diff` and the deploy each changed only `check_ha_entities.sh`.
- The 23:40 cron run on dockassist logged `device grace 1440 min for 'Eve Door 20EBN9901': 12 entities` and was green.

**Not verified on the host:** a real Thread drop under the new window. The next one should show the door entities "inside grace" and no page.

## 2026-11-25 — the UniFi VM's alert issues could never close: the sweep knew it by another name

**PER-180 and PER-191 stayed open 12 and 6 days after their faults cleared.** The filer logged "unifi-os-vm not observed this sweep; absence proves nothing" every hour. Alerts carry the host's own hostname (`unifi-os-vm`), and the filer closes an alert's issue only once a sweep has observed that name. The sweep listed the VM as `unifi`, its DNS name, since PER-127. PER-180 was only ever opened by the alerts forced during the rehearsal and the cutover.

**Decided: the sweep lists hosts by hostname, and an optional `dns_name` says how to reach one that DNS publishes under another name** (`group_vars/agent.yml`). The VM is `unifi-os-vm` with `dns_name: unifi`, because `unifi-os-vm.internal` does not resolve. `ssh_config` pins the host key to the DNS name, so the rename kept the key already trusted rather than trusting a new one on first contact. Renaming the DNS record instead would have been a firewall change for the same result.


## 2026-11-25 — a phone at rest is silent, and the presence check now asks only whether it is lost (PER-197)

**The check paged "FROZEN on home" on Candela on 11-20 and 11-23 while she was home and her phone was fine.** The rule was "quiet at home and ignores `request_location_update`". The recorder showed both halves were wrong. A phone at rest reports almost only on charging transitions, so silence at home is normal. Her app was demonstrably alive while ignoring the request, and HA's docs say not to rely on it.

**Decided: the check exists to notice a lost phone, not a same-day freeze.** A phone in use must be charged, and the app reports on every charge. So the check pages when no entity of a phone has reported in `presence_stale_hours` (20), home or away. "Any entity" means the tracker plus every sensor named "<device name> …". `notify.<phone>` is excluded, because HA moves its stamp when it pushes *to* the phone. The location request is gone. A restart's restored stamps are ignored, and each phone's last real report is kept in `~/.log/presence_last_seen.json` across restarts.

**Accepted:**
- **A gap.** A phone that freezes while its owner is out keeps them `home` for up to 20 h. PER-198 (a second signal) exists to close that gap if it matters.
- **Occasional pages on a phone at rest.** 20 h is a choice, not a measurement. Over 11-14..24 the longest silence was 9.4 h on one phone and 30.5 h on the other (home, not charged). If it pages at rest, raise the threshold; ~36 h covers everything seen.

Verified:
- Unit cases pass under sh and dash, and six deliberate mutations each fail at least one case.
- `--check --diff` changed only the script and removed the old probe state.
- Deploy reported `changed=2`, then `changed=0`, with one host.
- The deployed script on dockassist is green with 2 persons and 2 phones, and its state file holds both trackers.

**Not verified on the host:** an HA restart while a phone is silent. Only the stub covers it.

## 2026-11-20 — the UniFi controller moved to UniFi OS Server, and the old one is gone (PER-127, PER-128)

The standalone Network Application's line had ended: 9.4 got no fixes, and
Ubiquiti's apt suites past 10.4 are empty. The controller moved to UniFi OS
Server 5.1.42 (Network 10.5.67) in a Debian 13 VM, VM 105, at the old address,
10.30.40.201. The cutover on 2026-11-15 took 26 minutes of work. The
before/after `unifi-state` captures were identical, and all four APs came back
adopted with no set-inform. Daily off-host backups ran from 11-16. CT 101 was
destroyed on 11-20, and with it went the `unifi` role, its group vars, its two
check scripts, the cutover preflight and the standalone code paths in
`backup_unifi.sh` and `unifi-state`. The runbook is now a rebuild procedure
([unifi_os README](../../ansible/roles/services/unifi_os/README.md); standing
rules in [ARCHITECTURE_DECISIONS.md](../ARCHITECTURE_DECISIONS.md#unifi-controller--unifi-os-server-in-a-vm-2026-11-11)).

Decisions worth not re-deriving:

- **The 9.4 backup restored straight into Network 10.5.67** (PER-178), so the
  in-place hop to 10.6 was never needed. The restore skips every controller
  account: the read-only one is re-created by hand.
- **Daily autobackup only as settings-only** (`autobackup_days: 0`). Network
  10.5 refuses daily with history and quietly fell back to Mondays.
  `backup_unifi` now refuses a file 26 h old or more, which catches a weekly
  schedule on its second night.
- **Provisioning drops the Wi-Fi; the gap does not.** The APs served 21
  minutes with no controller and logged no event. The ~20 s drop per client
  came when the new controller provisioned them.
- **Updates are automatic** (Ignacio, 2026-11-20): UniFi OS, Network and AP
  firmware, once the controller had run quietly with daily backups. The hand
  procedure under a dead-man timer is for rebuilds and moves.
- **Ubiquiti's empty apt suites no longer matter:** nothing installs from them,
  and UniFi OS updates itself.
- **The curlbin management URL stays in the backup logs** (declined by
  Ignacio, 2026-11-20; it was a TODO item since 11-10). He uses it. Known
  trade-off: it can delete or replace that upload without basic auth, and
  read_agent can read it through `agent_read` and in `/tmp/backup_url_*.txt`
  (mode 0664). Reopen on an event, not a threshold.

## 2026-11-15 — a key removed from the gist kept working from the fallback file (PER-182)

sshd takes a key from the live gist lookup **or** `~/.ssh/authorized_keys`, and only
Ansible wrote the file. So it lagged the gist both ways: on 11-11 cwwk's copy was five
weeks old and missing two of seven keys, and "remove it from the gist" did not revoke
a key anywhere until that host's next run.

**Now:** `authorized_keys_sync.timer`, every 15 min on every Debian host, rewrites the
file from the gist. One guard for both writers: `scripts/ssh/authorized_keys_validate`
is what the timer runs and what `github_authorized_keys.yml` runs (its text, via
`sh -c`, so check mode works on a fresh host). Every change posts the added and
removed fingerprints to #home-alerts; a refused list posts once per distinct list; a
failed fetch leaves the file alone and fails the unit, which the health check's
failed-unit check reports. Revoking a key is now "edit the gist, wait ≤15 min"
([ARCHITECTURE_DECISIONS.md](../ARCHITECTURE_DECISIONS.md)).

Decisions worth not re-deriving:

- **"Changed" means the fingerprint set changed, not the bytes or comments.** The
  unit test caught the fight before it shipped: `authorized_key` writes a comment-less
  key as `type blob ` (trailing space), `ssh-keygen -l` reports that as a different
  comment, and a byte or comment comparison would have had the timer and Ansible
  rewriting each other forever. The module itself rewrites only on a set change.
- **The service runs as the infrastructure user, not root,** though the issue said
  root: the account can write its own file, so root added privilege and nothing else.
  `ProtectSystem=strict` with only `~/.ssh` writable; works in LXC with `nesting=1`.
- **Not a write from `update_keys`:** it runs pre-auth as `nobody`, on demand of anyone
  who can reach port 22.

**Forced on CT 199 (2026-11-15), against a stand-in gist file and a local Slack
capture** (the real gist was not edited: a throwaway key there would have opened every
fleet host's live lookup for the test's duration):

| Condition | Result |
|---|---|
| Throwaway key added | timer fired on schedule (21:45:25), key written, its fingerprint posted |
| Live lookup blocked (`/etc/hosts`), key in the file | throwaway login **succeeds** (positive control) |
| Key removed, lookup still blocked | throwaway login **refused**; rig key still in; removal posted |
| Empty list / same list again / malformed list | file sha unchanged each time; posts 1 / 0 / 1 |
| Fetch fails | file unchanged, no post, unit `failed` in `systemctl --failed` |
| Non-key list through Ansible (`-e gh_keys=https://example.com/`) | play fails at the guard, with the reason; nothing written |
| `site.yml` twice | `changed=0` on the second run; timer then runs quiet against the real gist |

**Rolled out 2026-11-15** with `services.yml --tags keys --limit '!opnsense'` to the eight
Debian hosts. The dry run found cobra, hifipi, vinylstreamer and cwwk each missing the
same two of the seven gist keys; the run added them. The second run was `changed=0` on all
eight. Each host's fallback fingerprints then matched the live gist (7 keys), and a
manual timer run succeeded everywhere, the four Debian 12 Pis included. Slack delivery
was proven on workbench-lxc with the deployed webhook: a forced refusal
(`KEYS_URL=https://example.com/`) posted to #home-alerts at 22:31 and left the file's
hash unchanged. opnsense was left out: the existing key task would rewrite a file
OPNsense regenerates from `config.xml`, and its keys belong in its UI.

## 2026-11-15 — a 250 m home zone reports arrivals before the door opens (PER-170)

**At 100 m, iOS reported half the arrivals after the entrance door had already opened.** On 2026-11-05 Candela came home to a dark flat: Away Mode had turned the lights off during a 17-minute errand, the phone reported the return 2.5 min after the door opened, and "Lights on when dark" waits another 2 min. Over 26 Oct–5 Nov, 3 of 6 arrivals were reported 1.3–1.7 min early and 3 were 2.5–4.5 min late.

**Decided: keep the home zone at 250 m** (`homeassistant_home_radius`, `3a5dcf7`). From 6 to 15 Nov, every arrival with a usable door reading (9 person-arrivals) was reported before the door opened, 1.7 to 14 min early. Entry now usually fires at the boundary: four of the five first `home` fixes I checked were 240–264 m out, and the fifth was at 157 m. Both dark arrivals lit the flat with nobody switching lights on by hand.

**The price, as observed:**
- On 12 Nov the phones read `home` at 240 m and 157 m and stayed nearby. The arrival lights came on 12 min before anyone came in, and Tado went to Home with them.
- Departures are now reported 3.3–12 min after the door, against 4.2 min in the single 100 m sample. Away Mode therefore runs 13–22 min after the last person leaves.

**Not tested:** short errands. No absence that week lasted under 188 min, so whether a short walk now skips Away Mode is still unknown.

**Rejected for now: the entrance door as the arrival trigger.** Its sensor (TODO 42) is unreliable both ways. Phantom opens would light an empty flat, and a stuck-open reading hides the next real arrival. It was stuck open again on 7–8 Nov (9.8 h) and unavailable for 5 h on 11 Nov.

## 2026-11-08 — retired phones registered themselves again, and the presence check paged on them

**Deleting a phone's `mobile_app` registration does not retire the phone while its HA login is valid.** The app registers again the next time it runs. Both retired iPhones did so (Candela's on 11-04, Ignacio's on 11-08), and HA restored the old tracker entity ids. Both persons listed the old trackers again. `check_presence_health` paged "FROZEN on home" on them for days, while the new phones reported hourly and `person.*` was right. The HA restart on 11-05 and the 250 m home zone (PER-170) were coincidences. Candela's old tracker had gone quiet about 27 h before the restart.

**Decided: a person is as live as their freshest tracker** (PER-172). HA's person entity already follows the most recent report. A silent or deleted tracker beside a fresh one is therefore a note, and probing and paging apply only when none is fresh. Pruning trackers by hand would have broken again at the next swap.

**Decided: revoke the old handset's refresh token before deleting its registration.** This reverses the 11-03 decision to leave the retired phones' tokens in place, because those tokens re-created the registrations. `auth/delete_refresh_token` deletes only the caller's own tokens. Another user's token is revoked with `POST /auth/revoke` from inside the container. That endpoint answers 200 even for an unknown token, so each revocation was proven with a refresh grant: 200 before, 400 after.

Verified:
- On the old code, cases 9a, 9b and 9d failed with the production message. Cases 9c and 9e (every tracker frozen, the only tracker deleted) still page.
- The suite passes against the deployed file on dockassist under dash.
- Deploy reported `changed=1`, then `changed=0`.
- The live check is green with 2 persons and 2 trackers.

**Not yet observed:** whether the cleanup holds for 48 h, meaning exactly two `mobile_app` entries on 2026-11-10.

## 2026-11-03 — a replaced phone left the presence sensors reading a dead tracker

**An iPhone migration creates a new `mobile_app` registration and a new `device_tracker`; it does not reuse the old ones.** Both household phones were replaced (2026-10-19, 2026-11-01). `person.*` picked up the new trackers correctly, but `binary_sensor.*_presence` were bound to the old entity ids: the primary read `off` with its owner at home, and the train commute automation, which triggers on its on→off, last fired 2026-10-16. `check_presence_health` also paged on the frozen tracker, because it walks each person's `device_trackers`.

**Decided: the sensors follow `person.*`, and the `ha_*_device_tracker` variables and vault key are deleted.** Repointing them at the new entity ids would have broken again at the next replacement. The retired registrations were removed from HA over its API, since they are registry state and not in this repo.

**The Cloudflare mTLS gate (PER-135) was not the cause.** The old phone's last normal report came about 9 h before the rule went cert-only, and neither new phone has been blocked in the last 24 h. Two same-named registrations also shared one notify service, because `mobile_app/notify.py` keys targets by device name; deleting the old entry resolved that.

Verified: second deploy `changed=0`, both sensors `on`, both phones answered `request_location_update` in about 5 s, presence check reports 2 persons and 2 trackers. **Not yet observed:** a real on→off of the sensors, or the newest phone reporting `not_home`, since its owner has not left home since it was registered.

## 2026-10-31 — the builder's code was right every time; its tests were not (PER-126 review)

**Five real inputs in 19 days of shadow mode, three merged, none without edits — and every edit was to a test.** PER-131 (test stub read `$4` for `$5`), #23 / PER-146 (new test failed CI's shellcheck SC2034/SC2329, and used GNU `date -d` so it reported a false finding on macOS), #25 / PER-148 (style: `Environment=NM_ONLINE_TIMEOUT` instead of rewriting `ExecStart`; the 180 s value was not grounded — on 10-28 wlan0 appeared ~2.3 min after boot and associated at ~7 min). Two hand-backs: #24 correct; #26 sound in outcome but built on Tier 2 misreading a flapping host as dead (PER-151). Builder spend ≈ $0.17 per merged PR; hand-backs record no cost, so the full figure is unknown.

**Decided: hold the work class and limits, and review on an event, not a date** — after three more real-fault or task PRs. A calendar extension was proposed and rejected: waiting does not produce inputs. Instead the queue was fed with six `builder` tasks from item 12 / PER-134 (PER-153–158), each repo-only, under the limits, with a test required to fail against `main`. The harness gap — it runs unit tests and the rig but not CI's lint — is PER-159.

## 2026-10-14 — every builder attempt failed its unit tests, whatever it changed (PER-131)

**A test-isolation leak, found by the first request.** PER-131, the first issue labelled `builder`, was handed back after two attempts (PR #21). Attempt 1 failed in `maintenance_window`, an unrelated suite, which listed `ssh cron fail2ban ufw` where the test sets `testsvc`. The health-check tests set `HEALTH_CHECK_CONF=/nonexistent` to mean "no config". The script then fell through to the host's own `/etc/monitoring/health_check.conf`, and on the workbench that file sets the real `CRITICAL_SERVICES`. The laptop and CI have no such file, so the suite passed everywhere except where the builder runs. Since the workbench got that file (2026-10-13), every builder attempt failed its unit tests, whatever it changed.

Reproduced on the laptop by planting a fleet-like config at `/usr/local/etc/monitoring/health_check.conf`: `maintenance_window` and `service_recheck` failed. After the fix (an explicit `HEALTH_CHECK_CONF` is the only file read), the full suite passed with that config still planted. Attempt 2 could not have found this, because the builder runs nothing itself; it widened its change past the 60-line limit instead.

**How PER-131 finished: merged with edits.** Two more faults surfaced on the retry. The 60-line limit counted the requested test (a 7-line fix with a 95-line test was refused), so code and tests are now counted apart: 100 and 400. The builder's PR edits failed silently (`gh pr edit … || true`), so PR #21 kept stale reasons; that is now a REST PATCH that fails loudly. Attempt 2's code was correct. Its test stub read the unit name from `$4` where `systemctl show -p LoadState --value <name>` puts it in `$5`, which one test run would have shown, and the builder can run none. It was merged as two commits: the builder's diff verbatim, under its own authorship, then the one-character human edit (plus a shellcheck directive CI needed). **That is the first real data point for PER-126: a correct change, failed by a test it could not run.**

**Proven on the way:** a `builder` request reached the build line, and Linear attached the hand-back PR to PER-131 on its own (title `[hand-back] PER-131: …`), so the link path works without the filer.

## 2026-10-14 — an alert reached the builder, and the builder rightly refused it (alert intake, PER-130)

**Alerts are now an input to the builder, proven live.** `6102355` adds the hand-off: when Tier 2 judges a #home-alerts fault to be `**Action:** repo-change`, `investigate.sh` writes a hand-off for each incident key the plan names, and the filer opens an `agent/fleet` issue from it. Proven by planting a misspelt critical service (`unattended-upgrade`) on workbench-lxc (`7099058`). The alert posted at 00:32. Tier 2 named the exact line, saw that the real daemon was running, and judged it a repo change. The filer opened PER-130 at 01:57 with the plan as a comment. The builder picked it up at 02:17.

**The builder handed it back, and that was correct.** Attempt 1 failed the unit tests. That was most likely not its change: see the next entry. The unit suite failed on the workbench whatever was changed. Attempt 2 declined: the typo was in `ansible/inventory/`, which the builder may not touch, and an alias in the script "would only hide it". Draft PR #20 changes nothing. The plant was reverted by hand. **The planted fault was badly chosen, because it sat in a path the builder's guard forbids.** A plant is only an end-to-end test if every stage is allowed to act on it. The builder's own leg, from issue to green PR, was already proven twice on Tier 1 issues (PR #17, #18), and it does not care where an issue came from, so no second plant was run.

Two defects in the hand-back body went to item 12: the issue URL is broken by the de-linking, and the decline reason is cut mid-word.

## 2026-10-13 — unifi-lxc trusted only the key Debian 13 refuses (item 45, PER-105)

Since September every `site.yml` stopped on unifi-lxc at `Update package cache`, which also held PER-87's fleet acceptance. The host's only Ubiquiti key was the 2011 RSA-2048 key (`4A228B2D…`), and its SHA-1 bindings fail Debian 13's `sqv` policy. Ubiquiti did not keep SHA-1, as forum threads assumed. It **dual-signs**: the same `InRelease` also carries a signature from an RSA-4096 key created 2026-04-01 with SHA-512 bindings (`FCF764DFE6488B0F899E91A17C84148C6904B09E`), served at `dl.ui.com/unifi/unifi-repo.gpg`. That signature verified on the live `unifi-9.4` `InRelease`. The new key is vouched for by its host (Ubiquiti's own download domain over HTTPS) and by signing the same release the old trusted key signs. No public rotation announcement was found.

`roles/services/unifi` now owns the source. It installs that key **pinned by sha256**, so an upstream key change fails the task rather than being trusted silently. It declares the repo with `deb822_repository`, and removes the install script's source and the old key. `apt-get update` is clean, `site.yml --limit unifi-lxc` converges with `changed=0` twice, and UniFi stays on 9.4.19: moving the suite is an app upgrade, a separate decision. Rejected: re-enabling SHA-1 in the crypto policy, or `APT::Key::GPGVCommand`. Both are common forum workarounds, and both weaken verification for every source on the host.

The same run found unifi-lxc's backup heartbeat still the pre-`3a527ff` `|| true` shape, an instance of COVERAGE blank 4 (role-owned drift). It was redeployed.

## 2026-10-13 — three items closed, one of them was never broken (items 9, 34, 38)

**Item 9, runaway-process detection (PER-10).** `check_runaway.sh` runs on all nine hosts. It samples `ps` every 10 minutes and alerts on a process holding ≥90% of a core for 3 samples, with a per-host ignore list in the inventory. Proven by forcing it: a busy-loop on cwwk reached `#home-alerts` at 08:31:52, and Tier 2 named the process correctly. The post-fan baseline is 49 °C idle, and 74 °C with 896 throttle events after 3–4 minutes of one pegged core. The item assumed the fan had silenced `check_thermal.sh` for this case; it had not, and the thermal check alerted too. The runaway check is still the detector worth having, because it names the process.

**Item 38, hifipi's two Spotify follow-ups (PER-62).** `spotify_event.sh` wraps `mosquitto_pub` in `timeout 5`. With the broker pointed at an unroutable address, the hook returns in 10 s, where it used to hang for 150 s and stop raspotify starting at all. `check_raspotify.sh` now names a 403 from Spotify instead of restarting into it. That part is proven by unit test only, since forcing it live needs Spotify to refuse the egress again.

**Item 34, the docker role "never" converging (PER-22): no fault.** `changed=2` appears only under `--check`, (observed, not traced in the module source: check mode cannot compare a forced download it does not make, and the repository task followed it). Two real runs on dockassist were `changed=0`. The key on disk is byte-identical to Docker's current key and was last written in January 2024. `force: true` stays: it is what picks up a rotated upstream key. **Run real twice before believing a check-mode `changed`.** Also, `--tags docker` on dockassist is not docker-role-only: Home Assistant's image-pull and container tasks carry the same tag, so add `--skip-tags homeassistant` when you mean the role.

## 2026-10-12 — the Tier 2 model could read two credentials through a tool nobody had restricted (item 48, PER-112)

**Item 48 suspected the bash allowlist, `cat ~/.agent/*`. The bigger hole
was a tool the config never named.** OpenCode 1.18.4's built-in permissions
are `"*": "allow"`, with only `.env` files and paths outside the project set
to `ask`. `opencode.json` narrowed bash, edit, write and webfetch and nothing
else. A headless run's `read` tool opened `~/.agent/last_anomaly.json`
(forced, non-secret target). The OPNsense and healthchecks API credentials
sat beside it, readable the same way.

Read from the 1.18.4 source, then forced live:
- `*` in a pattern is the regex `.*`, so `cat ~/.agent/*` also matches `../`.
  But a command that takes a path is resolved first, and a path outside
  `/home/choco` (OpenCode's project directory) is `external_directory`, which
  a headless run auto-rejects (`run.ts`: "auto-rejecting").
  `cat ~/.agent/../../../etc/hostname` was refused.
- The bash permission key is still `bash` (renamed in code to "shell", kept
  as "bash" "for compatibility"), and each tree-sitter-parsed command is
  matched separately, so `;` chaining doesn't slip through.
- ssh takes no path argument, so `-F`/`-i`/`-E` read local files unchecked.

Fix: a top-level `"*": "deny"` hides every tool but bash (forced: the model
listed bash as its only tool). Both credentials move to `/etc/agent/` beside
`agent.env`, and the old copies are deleted. ssh with an option before the
host is denied, and so is one right after it, spelled out per host because a
blanket `ssh *-agent -*` would deny `... qemu-guest-agent --no-pager`. The
sweep still read both credentials (8/8, no unknowns). What it does not fix:
the model runs as the account that owns the secrets (item 52).

---

## 2026-10-12 — the builder proves itself twice, and two ways its own merges went wrong (PER-85, items 50 and 51)

**Two planted faults each became a tested draft PR with no human in the
middle, and both PRs were merged without edits.** The first, a typo in the
isolation check (PER-117 → PR #17, $0.10), followed the Tier 2 plan's own
hypothesis. The second (PER-120 → PR #18, $0.05) was harder on purpose. The
investigator can list neither directory, so its plan guessed wrong. It
called the file transient and proposed removing it from the protected list,
which would have weakened a security check to silence it. Attempt 1 was
SIGKILLed mid-model-run, leaving no orphaned process and the attempt on
disk. Attempt 2 traced `--state-file=` in the role, wrote "It was not a
transient-file problem", and fixed the variable.

**Item 50: merging a builder PR closed its issue before the deploy.** The PER
team's Git automation moves a linked issue to Done on merge. PER-117 and
PER-120 both closed within seconds of their merges. Between merge and deploy,
the filer saw the live finding with no open issue and opened PER-121, a
duplicate with a plan that the builder would have attempted once the daily
cap reset. Fix (`3f1513f`): builder PRs carry `fleet#<n>` on
`builder/fleet-<n>`, and any `PER-<n>` the model writes becomes `PER <n>`.
Proven live with probe PR #19: unlinked for over 5 minutes, then linked
within seconds once `PER-120` was put in its title.

**Item 51, redesigned before building.** The ask was "a regression after a
builder fix gets a fresh build". The sweep's trigger, Tier 2's quiet window
and the builder's finished state each treat a same-key recurrence as the
old incident. But a fix that merged and did not hold is the builder's
judgement failing, and retrying would loop on it. So the filer now comments
once, 6 h after a merge, if the finding is still present, for a human. This
is unit-tested only (forced with the presence check removed). Waiting out
6 h live would add nothing the fake clock doesn't show.

*Corrected 2026-12-06 (PER-216):* the builder's finished state is per
issue (`builder/fleet-<n>`), not per key. A recurrence filed as a new issue
is new to the builder. What it lacked was the link: the new issue now names
the one before, does not repeat its plan, and a fix merged there that did
not hold sets `needs/decision`.

**A test-procedure lesson:** renaming an incident record inside
`~/.agent/incidents/` still counts as an open incident for the host. Tier 2
anchored on it ("same incident, never cleared") and skipped its diagnostics,
for $0.15. Move a record *out* of the folder to retire it.

---

## 2026-10-11 — cwwk keeps `choco`'s password: it is the only console login (item 47, PER-109)

**`ssh_hardening.yml` "Lock the user account password" would have locked
`choco`'s Linux password on cwwk at the next `services.yml` run.** On the
hypervisor that password is two things the playbook didn't account for:
- **the only console login.** root's password has long been locked by the same
  file, which is also why `root@pam` can't log in to the web UI;
- **the web UI login,** as `choco@pam`, which holds `Administrator` on `/`.
  Users, realms and permissions are all within reach of it; no root needed.

Locking it would leave a rescue boot as the only way in when SSH is down. So
the task now skips `platform_type == 'proxmox'`; every other Debian host keeps
the lock. Since `choco` has NOPASSWD sudo, that password is effectively root on
the hypervisor from the UI's node shell, so the UI login now also needs **TOTP**
(enrolled 2026-10-11).

**WebAuthn was tried first and dropped.** Proxmox needs a `webauthn:` entry in
`datacenter.cfg`, and the browser must trust the UI's certificate, which is
issued by Proxmox's own cluster CA. Trusting that CA would let root on cwwk
intercept any HTTPS from the laptop; trusting the leaf alone means redoing it
on each device at every renewal. Phishing resistance buys little for a
LAN-only UI.

| Check | Result |
|---|---|
| `services.yml --check --tags security --limit cwwk,cobra` on `main` | cwwk `changed=1` (the lock) |
| same, on the branch | cwwk **changed=0**, lock task skipped; cobra still runs it, `ok` (already locked) |
| `pvesh get /access/tfa/choco@pam` | one `totp` entry |

## 2026-10-11 — OPNsense owns its accounts; the playbooks stop locking them (item 44, PER-104)

**`bootstrap.yml` (imported by every `site.yml` with `always`) and
`ssh_hardening.yml` (via `services.yml`) both locked root's password on
opnsense, and `ssh_hardening` locked the infrastructure user's as well.**
OPNsense's own source says not to. `auth.inc` `local_user_set` unlocks root on
every user sync: *"The root account shall not be locked as this will have
side-effects such as cron not working correctly"*. It also unlocks every enabled
account, and writes `*` as each FreeBSD password hash, because the GUI and
console authenticate against `config.xml`. On the box, root's field is `*`, its
shell is `opnsense-shell`, and root has 11 cron entries. **So the lock could
never stick, and until the next sync it could break the firewall's root cron.**
Bootstrap's sshd `lineinfile` then failed outright, because OPNsense has no
`/etc/ssh/sshd_config`. That is why `site.yml` had never got past bootstrap
there.

**We made every task that touches OPNsense-owned state Debian-only,** rather
than special-casing opnsense task by task in reverse:
- root's password lock (both files) and the infrastructure user's (`ssh_hardening`);
- bootstrap's sshd edits;
- hostname, `/etc/hosts` and timezone. Unchecked, these would have renamed the
  running system to `opnsense`, appended to a generated `/etc/hosts`, and
  switched `CET` to `Europe/Madrid`.

The standing rule is in ARCHITECTURE_DECISIONS. It corrects the old one, which
kept `password_lock` on both platforms. Also gone: bootstrap's `root_nopasswd`
cleanup task. opnsense never carried one, and the 8 Linux hosts were cleaned on
2026-10-04.

| Check (`--check`) | Result |
|---|---|
| opnsense `bootstrap.yml` | before: 1 lock + `failed=1`; after: **changed=0, failed=0** |
| opnsense `services.yml` | before: the user lock + 2 files; after: **failed=0**, only the two monitoring scripts (ours) |
| 8 Linux hosts `bootstrap.yml` | changed=1 each: the package cache, as on `main` |
| 8 Linux hosts `services.yml --tags security` | changed=0 on 6. cwwk and unifi-lxc show the same change on `main`, so there is no regression |

Found doing it:
- **cwwk would have `choco`'s password locked by the next untagged `services.yml`**,
  and Proxmox's UI may log in with it. That is item 47, a decision.
- `check_ssh_security.sh` and `run_all_monitoring.sh` are created on every host,
  and nothing schedules either of them.
- Unverified: whether a `*LOCKED*` FreeBSD account refuses SSH under OPNsense's PAM
  stack. OpenSSH refuses one itself only with `UsePAM no`.

---

## 2026-10-11 — the test rig does what it was built for (item 3, PER-67)

**Goal 1 of [TESTING_GOALS.md](../TESTING_GOALS.md) is built.** A change to a
Debian host can now be proven before it reaches the fleet, from the workbench,
with no laptop and no tap. The three parts:

- **3a — run what had never run (2026-10-04, deployed 10-11).** Bootstrap's
  bare/root path could not bootstrap a fresh host at all. See the entry below.
- **3b — one command (2026-10-03).** `tests/rig_loop.sh`, run as `builder` on
  the workbench: destroy → create → converge → converge again requiring
  `changed=0` → destroy, always. It is driven over the `rig_ct` grant: five
  verbs on CT 198/199 through a forced command, still exactly 10 sudoers lines.
  It converges through `inventory_test/` only, with a fake vault, so a PASS
  means "this deploys", never "this works". Doing it found that bootstrap wrote
  GitHub's keys into **root's** `authorized_keys` on every host. That led to
  root SSH being removed from test containers and root's keys from the fleet,
  and to keys being served from a gist, because GitHub deletes account keys
  that are never used against GitHub (ARCHITECTURE_DECISIONS).
- **3c — `sandbox.sh --create` (2026-10-11).** It recreates CT 199/198 over the
  same grant, so a fresh box needs no tap either. It takes `rig_loop`'s lock for
  that VMID, destroys only after a yes, and refuses `--root`; a bare container
  is still made from the laptop, on purpose. Proven on the workbench as
  `builder`: absent → created, fresh Debian 13, 0 failed units; then `n` → aborted,
  nothing destroyed, no lock left. The control flow is pinned under dash by
  `tests/unit/sandbox_create_test.sh`. Removing the lock-release trap turns it
  red, and so does skipping the confirmation.

**Left over, and filed rather than folded in:** opnsense is unsafe to converge
(item 44, PER-104), and `wrapper_state_collision` still exercises as root
(item 46, PER-106). Neither changes what goal 1 proves.

---

## 2026-10-04 — bootstrap could not bootstrap a fresh host: its first run on a bare container (TODO 3a, PER-67)

**The bare/root path of `bootstrap.yml` (the only one where it creates the
infrastructure user) ran for the first time, on a `TEST_CT_BARE=1` CT 199, with
no flags, the way a new host is bootstrapped.** On `main` it never got past its
first task. The detection play probes `choco`, then `pi`, then `root`, but a
refused login is UNREACHABLE, which `ignore_errors` does not cover, so the host
left the play at the first probe. **Fixed with `ignore_unreachable` on that play,
and the conditions now read the probe's stdout instead of `is failed`.** An
unreachable result has no `failed` key, so `is succeeded` reads it as true and
would have picked `choco` on a host where `choco` does not exist.

The other three faults all come from one root cause: tasks used `ansible_user_id`,
which is root under `become`. Each was also redundant, so the fix was deletion:

| Task | What it did | Why deleting is safe |
|---|---|---|
| `Ensure user has sudo privileges` | wrote `/etc/sudoers.d/root_nopasswd`, on every `site.yml` run on every host | `system/preflight.yml` grants the connecting user's sudo, keyed on `ansible_user`. Replaced with a `state: absent` for the residue; delete that once no host carries it |
| `Lock password authentication for user` | locked root's password, again | `Lock root account` follows it; `ssh_hardening.yml` locks `ansible_user`'s |
| `Set up SSH keys from GitHub` (user-creation block) | fetched `github.com/<user>.keys`, missed by the gist migration | the gist's exclusive write replaces it in the same run (observed) |

📌 **`site.yml` imports `bootstrap.yml` with tag `always`.** Bootstrap runs on
every fleet host on every `site.yml` run, not only on new ones. That is why only
redundant tasks were deleted: the fleet's behaviour changes only by losing
`root_nopasswd`.

**Proof, CT 199:**

| Run | Result |
|---|---|
| `main`, bare | UNREACHABLE at the first probe, nothing ran |
| detection fix only, fresh bare | ok=34 changed=14 failed=0; `root_nopasswd` present (bug forced) |
| all fixes, fresh bare | ok=31 changed=11 failed=0, detected `root`; root SSH refused, `choco` + sudo works, root `/sbin/nologin` |
| second run | detected `choco`, **changed=0** |
| a planted `root_nopasswd` | changed=1, on exactly the removal task; the file is gone |
| `site.yml` ×2, fact cache cleared between | ok=112 changed=32 → ok=111 **changed=0** |

**Fleet, 2026-10-11** (`bootstrap.yml --limit 'all:!opnsense'`, merge `27ae0d1`):
all 8 Linux hosts carried `root_nopasswd`, and each removed it. The second run gave
**changed=0** on 7. unifi-lxc gave changed=0 up to an `apt update` failure that
was already there (item 45). opnsense was kept out because converging it would
lock root's password (item 44).

**Rig note, not a bug:** the provisioner installs the fleet's fail2ban jail
(`maxretry=5`). A bare run uses 4 of those 5 failures (an invalid user plus a
failed password for both `choco` and `pi`). Any other failed login within 10 min
bans the control machine: `Connection refused` for 10 min, cleared with
`fail2ban-client set sshd unbanip` through `pct exec`. A fresh real host has no
fail2ban yet. Also left as found: `connected_as_root` is always true under
`become`. That is harmless, because creating the infrastructure user is also
correct when connected as `pi`.

---

## 2026-10-04 — one fault, one paid investigation: Tier 2 dedup confirmed on a real alert (item 36, PER-58)

**Closed on a real fault, not a replay.** On the night of 2026-09-12/13
agent-lxc paid for 6 investigations ($1.57) of one fault: the Slack watch keyed
on message text, anomaly mode keyed on the whole finding set, and the two modes
shared no state. Since `44cf961`, incidents are keyed by **host + subject**,
shared by both modes, with a 26 h quiet window and a $2/day cap. Rationale in
[`ARCHITECTURE_DECISIONS.md`](../ARCHITECTURE_DECISIONS.md).

**The reading:** the Eve Door Thread drops on dockassist (03 and 04 Oct) went
through three episodes in about 30 h and posted 9 `check_ha_entities` messages.
They produced **one** incident (`dockassist.ha-entities`) and **one** paid run
($0.35). The later polls log *"already investigated … not re-billing"*.

**The first real test failed, and was fixed before this one.** On 2026-09-21 a
Tado radiator billed twice ($1.17). HA's own `Heating offline` alert named no
host and keyed `alert-…`, while the wrapper's alert keyed
`dockassist.ha-entities`. Fixed in `5cfdfda`: the three HA automations that
overlap the check append `(Host: dockassist, Subject: ha-entities)`, and an
explicit title `Subject:` wins. Naming the host alone would not have fixed it,
because `offline` keys as `reachability`.

**Still unexercised live:** an HA heating, smoke or gas `unavailable` alert
joining that incident. It is covered by `incident_dedup_test.sh` Part 3 (the
verbatim 09-21 messages: 1 run instead of 2). **Reopen on the event:** an
`alert-*heating*`, `alert-*smoke*` or `alert-*gas*` incident billed alongside
`dockassist.ha-entities`.

---

## 2026-10-04 — a Home Assistant restart is not the phone answering, and the Eve doors get a day's grace

**Presence (`533daf4`).** Candela's Companion App went silent about 01:00, and
`check_presence_health` paged correctly at 20:30 (stale, home, no answer to
`request_location_update`). At 21:13 an Ansible deploy restarted HA, which
restored every entity with `last_reported` set to boot + 34 s. The 21:30 run
then sent "✅ all reporting" and dropped its outstanding request. Cloudflare
showed no request from her app at all. **We now distrust a stamp within 5 min of
the container's `StartedAt` while a request is outstanding, because otherwise
any deploy during a freeze buys another 18 h of silence.** Left open on
purpose: a restart *before* the probe starts still resets the 18 h clock. That
delays detection but never gives a false all-clear. Tests 8a–8e; on the old
script, 8a fails with tonight's exact message.

**Eve doors (`ha_entity_health_grace_overrides`).** Both sensors, not one,
dropped off Thread 21 times between 09-04 and 10-04. Every drop healed on its
own, the longest after about 6 h. One border router serves them. Their door
state drives nothing that matters, and a dead battery reads `unavailable` for
good. **We gave them a 24 h grace rather than an allowlist, because that still
pages a dead battery while ignoring transient drops.** No mesh hardware, which is
consistent with the PER-23 decision below. Reopen if a drop outlives 24 h and
then recovers.

---

## 2026-09-28 — the test rig ran nothing: dead webhook tokens were the wrong shape, and the rig now owns its vault (item 43)

**Two faults, one fix, and the second was the reason the first went unnoticed.**

**The rig executed no checked scripts, ever.** `enhanced_monitoring_wrapper`
validates its webhook argument against `T[A-Z0-9]*/B[A-Z0-9]*/[a-zA-Z0-9]*`
and exits with a *usage error* before invoking the script it wraps. The test
inventory set `logging_token` and `alert_token` to
`TEST/TEST/testcontainernotarealwebhook` — dead, as intended, but the wrong
**shape**. Every cron the roles installed on CT 199 failed identically at that
gate: no check ran, no state file was written, no alert path was touched.

🔴 **The unit suite was green throughout**, because
`tests/unit/wrapper_alert_dedup_test.sh` already used shape-valid fakes. Two
halves of the test estate disagreed about what a fake token looks like, and the
half that was wrong was the one running against a real host. Found by the
workbench container itself (PER-66's acceptance test), which is the first thing
that box produced.

**Forced in both directions on CT 199**, not inferred: before, a deployed cron
line run by hand returned exit 1 and `Monitor webhook format invalid`; after,
the same line returns exit 0 and `~/.logs/system_health_check.log` shows the
health check actually completing. That path had never executed on the rig.

**The rig now owns its own vault.** `ansible/inventory/test_hosts.yml` moved to
`ansible/inventory_test/hosts.yml`, a separate inventory *directory* — Ansible
resolves `group_vars/` per directory, so this is the only way it can carry
`group_vars/all/vault.yml` holding nothing real. `main.yml` is a symlink to the
fleet's, so the non-secret defaults cannot drift. Host-level token overrides are
gone: the "cannot page a real channel" guarantee now lives in one place instead
of being restated per host.

This is what lets a throwaway container be converged by something that is not
the laptop — the workbench included — without any fleet secret existing on it.
Measured: `bootstrap.yml` and a full `site.yml` reach `failed=0`, and a second
run is `changed=0`.

**One entry in that fake vault is real and has to be:**
`vault_infrastructure_user: choco`. The fleet vault never defined it, so
`main.yml` fell back to `lookup('env', 'USER')` — `choco` on the laptop,
`builder` on the workbench. Left to the fallback the rig works from one machine
and fails at SSH from the other, blaming the wrong account. It is a username,
not a credential.

**The rule this leaves behind:** a fake credential still has to survive every
validator on the path it travels. Dead is not enough — keep the character
classes of the real thing, slashes, dots, `+`, `=` and all. A fake that fails
validation does not test a failure path; it removes the path from the test.

---

## 2026-09-27 — Slack cannot reach the workbench, and the two ways round it are both worse than not doing it (parked)

**Parked, not queued.** Diagnosed, nothing broken, no fix worth building today.
Recorded here so the next person asking "can I just @Claude the workbench from
Slack?" gets the answer without re-deriving it.

**The question.** The workbench (CT 104, PER-66) is an always-on box that serves
Claude Code sessions to the phone. `@Claude` already works in Slack — verified,
the bot is `U0BUU5B0XSL` in `#agents`. So can the Slack one use that box?

**No, and the estate already had the evidence.** Claude in Slack spawns a *cloud
session*; Claude Code's own comparison table lists it as running on "Anthropic
cloud", against Remote Control's "your machine". The proof is in the Slack
history: on 2026-09-06 that bot answered a question about `~/.agent-context` with
*"This is a Linux cloud container: there's no /Users/choco, and ~ is /root… I'm
running inside a fresh clone at /home/user/dotfiles"*. It was never on a machine
here.

**The mechanism that would do it exists, and is out of reach.** Self-hosted
environments route cloud sessions — *including Claude Tag (Slack) sessions* — to
infrastructure you control. It is **Team/Enterprise only, public beta**; this is
a Pro account. The docs send Pro and Max users to Remote Control instead, which
is exactly what the workbench already runs. And it would not be "the workbench
session" in any case: a self-hosted environment needs a **runner**, a separate
long-lived process that polls Anthropic's queue and spawns a *fresh* session per
task from a clean clone. Same container, different software, its own fleet ops.

**The other route is Channels, and it does not fit either.** A channel pushes
messages *into* an already-running local session, the mirror image of Remote
Control pulling. Telegram, Discord and iMessage ship; **Slack does not**, so it
would mean writing a channel plugin against a research-preview API.

🔴 **And `claude remote-control` rejects `--channels` outright** — forced, not
assumed: `Error: Unknown argument: --channels`. So channels and the Remote
Control server cannot be one process. The workbench would have to run a second
Claude Code process purely for the channel, which is more moving parts than the
idea is worth while the phone app already reaches that box.

Worth knowing if this is ever revisited: the channel permission relay means
*anyone who can reply through the channel can approve or deny tool use in the
session*. On a box holding a GitHub write token, the sender allowlist is the
whole control.

**Reopen on an event, not a whim:** moving to a Team plan (self-hosted
environments become available), Slack shipping as a first-class channel plugin,
or `remote-control` gaining `--channels`. Not on "it would be nice".

---

## 2026-09-23 — the Thread SPOF stays: the outage it would guard against is already fixed twice over (PER-23)

**Decided: no second Thread border router. Closed as accept-and-monitor**,
**because** the 17–22 Aug outage this item was raised to prevent had two real
causes, and both are already fixed and verified independently of how many
border routers exist:

1. **The route, not the router.** The 5-day outage wasn't "only one border
   router exists" — dockassist's route to the Thread mesh prefix aged out when
   the HomePod roamed VLANs for AirPlay. Fixed 2026-08-23 with a dedicated
   IPv6-only `wlan0` leg (`thread_wifi_link`) plus a deploy-time guard that
   asserts the route actually arrived, not just that the radio associated. See
   *"the door sensors were fine; their only road had moved,"* above.
2. **The silence, not the mesh.** Nothing paged for five days because every
   check watched machinery (host/container/service), not HA entities. Fixed
   2026-08-25: `check_ha_entities.sh` runs every 10 min, 15-min grace, and was
   verified with a real forced failure — stopping `matter-server` dropped 10
   entities, alerted on `#home-alerts` in 45 s naming both door sensors by
   name. See *"a controller with every device offline used to read as
   green,"* above. No Thread-related recurrence since.

**What's left is narrower than the original problem:** only "the HomePod is
fully down/unreachable" (not just roaming) still has no fallback path — and
that would now page in 15 minutes instead of staying silent for 5 days. For a
home network, a 15-minutes-to-page / fix-when-convenient posture is an
acceptable trade against a ~€25 backup OTBR (option a in the original item),
which would harden a failure mode that's already rare and fast-detected.

**Before closing, verified from Home Assistant's own docs**
(home-assistant.io/integrations/thread/) that option (a) would have been
viable if chosen: HA's Companion app supports importing an Apple Thread
network's credentials ("Send credentials to Home Assistant"), and HA
explicitly supports multiple border routers sharing one network. Not
purchased — the decision made buying moot, not the technical gate.

**Refused, do not re-propose** unless a fifth-Aug-style outage or a longer one
recurs: buying a USB 802.15.4 dongle for a second OTBR on dockassist. Reopen
condition matches the pattern used for the floor lamp (item 27) and the door
sensors themselves — a recurrence, not a hunch.

---

## 2026-09-19 — three overdue readings land: NIC stalls gone, a ratio floor set, and cwwk's thermal alert learns the difference

**Items 18, 1d and 35 (PER-5, PER-6, PER-7) — all three were readings waiting
on time, not on work, and all three landed 2026-09-19/20.**

**18 / PER-5 — dockassist's NIC stalls: zero since the fix.** 14.6 days after
the 2026-09-05 speedtest resize (4×5 tests/6h → 2×3 tests at 03:07/15:07),
`journalctl` showed **zero** `NETDEV WATCHDOG` events, against ~9.5 expected
at the old 0.65/day baseline (≈0.01% chance of that under the null). The
journal held a single continuous boot since before the deploy, so nothing was
lost to a reboot. No `ethtool` or driver workaround touched, per the item's
own warning. Closed unambiguously.

**1d / PER-6 — VPN/direct speed ratio floor set from real data.** 28 paired
runs over ~14 days gave a tight, well-behaved distribution (download ratio
min 0.9739, median 0.9947, stdev 0.0064). `speed_comparison_min_ratio: "0.90"`
deployed to `group_vars/agent.yml`, verified live and `changed=0` on a second
run. One real outlier surfaced in the *upload* ratio (0.75, tied to a Mullvad
relay swap) — moot, since `compare_speed_paths.sh` only ever checks
`ratio_down`. The "two consecutive runs" smoothing the item's prompt
described was never built; skipped deliberately, nothing in 14 days of data
suggested it was needed.

**35 / PER-7 — cwwk's thermal alert now knows the difference between a
backup and a fault.** `check_thermal.sh` previously used one uniform
WARN/CRIT pair for both the nightly backup window and everything else, so it
fired at random on a known, accepted event. Now: CRIT (500 throttle
events / 95°C) applies at all times, unchanged. WARN is suppressed entirely
02:55–03:20 (measured across 9 real nights: peaks 66–88°C, 0–143 throttle
events — nowhere near CRIT). Outside the window, WARN was **raised**, not
tightened as originally floated: real data showed a daily
`apt-daily-upgrade.service` burst alone produces 45 throttle events and the
host's own monitoring cron heartbeats spike to 80–81°C, both benign. New
outside-window WARN: throttle 60 (was 20), temp unchanged at 85. Verified
with 7 forced-failure cases on the real host (fake counter file, shadowed
`sensors` binary) before deploying — WARN suppressed/fires correctly on both
sides of the window, CRIT never suppressed either side. Deployed via
`deploy_monitoring.yml --limit cwwk --forks 1` (not `site.yml`, per the
item's own warning about that playbook not touching this role), `changed=0`
on the second run.

📌 **Testing note worth keeping:** the historical replay data for the
2026-08-29 CRITICAL night and the 2026-08-07 runaway had already rolled off
`thermal-history.log`'s 10-day retention by the time this reading happened —
confirming both incidents still fire relied on the fact that CRIT itself
was left untouched (already established to fire on both, from the item's own
prior record), not a fresh replay of raw historical data.

## 2026-09-17 — a healthy phone that stays home is not frozen, and paging said it was (PER-57)

**What happened.** `check_presence_health.sh` paged `#home-alerts` FROZEN four
times in six days (11, 14, 15, 16 Sep) for Candela's iPhone. Three separate paid
Tier-2 investigations ($0.26–0.39 each) all concluded the Companion App had
stalled on her phone. All three were wrong: HA had been up with zero restarts
since 10 Sep, and she was simply home.

**Root cause: the rule, not the phone.** The check paged on "tracker silent
past `presence_stale_hours` (18 h) AND reads `home`". iOS only reports location
on a zone change, a significant move, an OS-scheduled background fetch, or when
asked — a phone that stays indoors can go quiet for a day or more and still be
healthy. The 18 h threshold came from a 7-day sample where both phones left the
house daily, so it never saw the case it then broke on. No threshold fixes
this: a weekend at home is a 48 h gap.

**Fixed by asking instead of assuming.** Past the threshold and still `home`,
the check now sends the tracker's phone a `request_location_update` push —
invisible to the owner, per the Companion App's own notification docs. The next
cron run reads `last_reported`: moved means the phone is stationary and
healthy; unmoved after `presence_probe_answer_minutes` (20) means FROZEN, and
pages exactly as before. Requests are capped at one per tracker per
`presence_probe_interval_hours` (6 h), because HA's push relay enforces a
per-device daily quota that phone's real notifications also depend on. Being
unable to ask — no matching `notify.mobile_app_*` service, an HTTP error, an
unwritable probe-state file — pages rather than passing, so a broken probe path
can't read as a healthy phone.

**Verified in three layers.** `tests/unit/presence_health_test.sh`, 19 cases
against a stubbed HA: the pre-fix script fails 13 of them, including a case
built from the exact PER-57 state (32 h silent, home, phone healthy). Two
mutants — never paging on an unanswered probe, and matching the notify service
by entity id alone (no `_2` suffix stripped, no friendly-name fallback) — each
fail a distinct case, so the suite isn't just checking "does it run". On
dockassist: the guessed notify service name (`mobile_app_iphone_de_candela`)
was confirmed live via `/api/services`, and a real push round-tripped in ~1 s
(`last_reported` moved the second after the request was sent).

**Deployed and idempotent.** `services.yml --limit dockassist --tags
monitoring`: `--check --diff` showed only `check_presence_health.sh` changing,
first real run `changed=1`, second `changed=0`. The wrapper's own state file
(`presence_health.json`) shows the failure streak clearing to empty
(`failure_since`/`failure_runs`/`failure_alerts` all blank) and `#home-alerts`
has stayed quiet since.

**Not yet observed: a real frozen-tracker page under the new logic.** Nothing
has gone stale-and-home since deploy, so the probe-state file
(`~/.log/presence_probe.state.json`) hasn't been exercised live — only the
stub suite has. The mechanism (ask → wait → clear or page) is unverified in
production until that happens naturally.

See [[silence-is-not-frozen-ask-the-device]] for the general lesson: a "no
news = broken" check on a device that only speaks on change needs a way to ask
it before paging, not a better-tuned threshold.

---

## 2026-09-16 — an alert that fails to send is never retried (PER-60)

**What happened.** On 2026-09-13 vinylstreamer's `wifi_reconnect.sh` tried to post
*all layers failed* to `#home-alerts` over the wifi that was down. The send failed,
was logged only on the host, and repeat suppression then held every later attempt
back as *unchanged* — so the one alert describing a 2.5 h outage never arrived.

**Confirmed the layer, then fixed it.** `enhanced_monitoring_wrapper` advanced its
repeat-suppression cooldown (`FAILURE_ALERTS`, `NEXT_ALERT_EPOCH`) before checking
whether `send_slack_notification` actually returned success — an undelivered page
was recorded exactly like a delivered one. Each branch that advances the cooldown
now also records what to roll back to on a failed send.

**Decided: the rollback target is per-branch, not a single pre-run snapshot** —
because a NEW/changed fault's failed send must roll back to "no cooldown yet", not
to whatever cooldown timestamp a PREVIOUS, different fault left behind. A shared
snapshot would let fault B's failed retry inherit fault A's still-future cooldown
and be wrongly suppressed. Caught this by reasoning through the edge case rather
than by it failing a test first; it now has its own pinned regression case.

**Verified.** 4 new cases in `tests/unit/wrapper_alert_dedup_test.sh` against a
stubbed `curl` failure — undelivered alert counts as nothing sent, retries once the
webhook recovers, steady-state backoff is unaffected afterwards, and the
cross-episode rollback edge case — all green alongside the existing 15. Confirmed
the fix does something by reverting it locally and watching the new edge-case test
fail, then restoring (`5f02564`, merged `7665d78`).

**Deployed and idempotent.** `deploy_monitoring.yml` across all 8 hosts: first run
`changed=2` everywhere (the wrapper + the cron-restart handler), second run
`changed=0` everywhere, `unreachable=0` / `failed=0` throughout.

**Not done: a live forced-failure check on a real host.** `read_agent`'s sudo is
scoped to read-only diagnostics and cannot read into `/home/choco/.scripts/`
(`0700`) or run arbitrary commands there — attempting to widen that for a one-off
check would be exactly the kind of quiet scope creep `TESTING_GOALS.md` warns
against, so it was not attempted. The laptop suite is the established, sufficient
verification for this file (see the sibling test's own header); this entry states
plainly that the live-host leg was skipped rather than faked.

**Left alone on purpose: item 5 (PER-15), tokens out of cron command lines** — same
file, but no overlapping diff, sequenced as asked rather than done in parallel.

---

## 2026-09-14 — two dead Mullvad relays found three days late, and a peer swap that looked broken

**What happened.** Around 2026-09-10 Mullvad marked the relays behind NL1 and NL2
inactive. VLAN 40/80's failover group fell to NL3, whose exit Spotify refuses — which
is what killed raspotify on hifipi (item 38). **Nothing alerted for three days.**

**Decided: relay state is an alert on change, never a failing check** — because
otherwise a retired relay fails silently (the peers point at relay hostnames), and
`#home-logging`, the first home for the signal, is where a change goes to be missed.
agent-lxc polls Mullvad's public relay API hourly for the relays the peers use and
posts transitions to `#home-alerts`, weekly reminders to `#home-logging`, quoting
Mullvad's own `status_messages` when there are any (`bdc2cf7`, `3564698`).

**Decided: no OPNsense API privilege for gateway state** — because every privilege
that exposes it also grants something the read-only key must not have: *System:
Gateways* grants write access to routing settings, *VPN: WireGuard: Status* grants
service control. healthchecks already watches reachability. Recorded in
`ARCHITECTURE_DECISIONS.md`; do not re-propose it.

**Decided: fixes stay manual, and not on the first alert** — because an automated swap
on the internet single point of failure that picks wrong takes two VLANs offline, and
because Mullvad never says whether an inactive relay is in maintenance or retired
(not in either relay API, not on its servers page, nothing public). The runbook is
[NETWORK.md → Replacing a Mullvad peer](../NETWORK.md#replacing-a-mullvad-peer-runbook).

**The trap that made a correct swap look broken:** after NL1's peer moved to
`nl-ams-wg-301` the tunnel handshook, but dpinger showed 100% loss — changing a peer
does not re-add the gateway's routes, so the monitor pinged out the WAN. Re-applying
routing fixed it; deleting a WireGuard instance had also left a dead `wg13` behind.
Both are steps in the runbook.

**Left as is, by decision:** NL2 (relay inactive), NL3 (relay unlisted but working),
and the ES/US/UK gateways — Ignacio monitors them. **If every NL member is down,
VLAN 40/80 fall back to the WAN unencrypted** (`skip_rules_gw_down` unset, OPNsense's
documented default); the one-field mitigation, UK1 as tier 4, is described in
[NETWORK.md → Failover](../NETWORK.md#failover--and-what-happens-when-a-group-runs-out).

## 2026-09-02 — PMF on the IoT SSID: tested, refused, and closed rather than deferred

Item 31 was the successor to the item-24 disclosure work — the change that would
have removed the weakness rather than the note about it. **Ignacio tested it and it
does not work: the IoT devices cannot associate with PMF enabled.**

🔴 **So it was discarded, not deferred.** That distinction is the whole entry.
Leaving it in the queue as "the real fix, pending" would have parked a task that,
if a future session ever executed it, takes the heating and the mains plugs offline.
**A control that disables what it protects is not a control**, and a backlog item
that breaks the house is worse than no backlog item.

**The argument that will be made again.** Someone — human or agent — will read
`docs/NETWORK.md` finding 9, see `pmf_mode=disabled` in front of the segment that
switches mains power, and propose enabling it. That reasoning is *correct*: the
finding is accurate and the severity is accurate. It does not reopen anything,
because the fix was tested on the actual hardware and rejected on availability
grounds. Recorded as a standing rule in `ARCHITECTURE_DECISIONS.md` precisely so the
next reader hits the refusal before the work.

**What limits the residual, none of it PMF-dependent:** the IoT VLAN is the most
restricted segment in the estate (its gateway does not answer ICMP from inside it),
and the attack needs RF proximity — it is not remotely reachable. What would
legitimately revisit this is PMF-capable replacement hardware, or moving the
mains-switching devices to an SSID that can run `optional`. Both are hardware or
topology changes, not a toggle.

📌 **This also settles what the item-24 redaction was worth.** The framing all along
was "redaction is not remediation, PMF is the real fix." With PMF ruled out,
redaction turns out to be the *entire* available mitigation — it narrows remote
recon and nothing narrows the weakness. Worth stating plainly rather than leaving
the earlier, more optimistic framing standing.

## 2026-09-04 — Apple Home was dead for two days behind seven green checks

**Decided: delete the wrong answer rather than narrow the race, and add the
first check on this host that looks at what Home Assistant *publishes* rather
than whether it is alive.**

### What happened

dockassist rebooted 2026-09-01 19:17. Apple Home showed every accessory as
"No Response" until Ignacio reported it on 09-03 and the container was
restarted. The boot journal has the whole thing:

| Time | Event |
|---|---|
| 19:22:58.58 | NetworkManager declares `startup complete` — **eth0 still carrier-down** |
| 19:22:58.59 | `network-online.target` reached; `NetworkManager-wait-online` finishes |
| 19:23:02.71 | eth0 carrier comes up, DHCP transaction begins |
| 19:23:05.72 | `docker.service` starts → HA container starts |
| 19:23:37.39 | HA zeroconf: `Error with socket 16 (('172.17.0.1', 5353)): Network unreachable` ← **binds here** |
| 19:23:47.85 | eth0 DHCP **fails** (`ip-config-unavailable`), retries |
| 19:23:56.58 | eth0 gets 10.30.100.100 — **19 seconds too late** |

At 19:23:37 the only IPv4 on the box was docker0's 172.17.0.1, so HA published
all three HomeKit bridges there. Nothing re-bound them. docker0 was later
brought DOWN, leaving the bridges advertising a dead address for two days:

```
$ avahi-resolve -n <ha-homekit-id>-hap.local
<ha-homekit-id>-hap.local	172.17.0.1
```

*(the HomeKit instance id is redacted per the disclosure rule — it identifies
this install and adds nothing to the finding; the finding is the address.)*

🔴 **`network-online.target` is a lie on this host.** `NetworkManager-wait-online`
is enabled and did run — NM considers a carrier-down device settled and reports
startup complete anyway. Do not reach for it as a boot-ordering guarantee here.

### The fix, and why it is not the obvious one

**Chose: `{"bridge": "none"}` in `/etc/docker/daemon.json`, not tighter boot
ordering.** Every container on dockassist runs `network_mode: host`, so the
default bridge carried no traffic and existed only to be picked by mistake.
Ordering fixes narrow a race; deleting the address removes the wrong answer
from the set. Verified after apply: docker0 gone, 172.17.0.1 absent from the
host, all four containers healthy, pairings intact (same accessory IDs, `sf=0`).

`daemon.json` renders from `docker_daemon_options`, defaulting to `{}` so the
file stays unmanaged for any other host that ever enables the role. Only the
`homeassistant` group opts in, where all four containers are verified
host-networked. **User-defined bridge networks are unaffected — only the
default one is suppressed.**

### Why nothing caught it — the part worth keeping

**Seven checks run on dockassist and all seven were green for the full two
days:** Docker daemon up, container up, `curl http://localhost:8123` answering,
entities valid, trackers fresh, NIC fine, HA heartbeat flowing.

📌 **They were not broken. They were all pointed inward.** Every one asks "is
Home Assistant alive, as seen from the machine Home Assistant runs on?" The
failure was entirely in what HA publishes to the rest of the house, so the
suite was structurally blind to it. **The only detector in the loop was a human
opening the Home app.**

⚠️ **`check_avahi.sh` is the cautionary case.** It already existed (on the audio
hosts) and asserts `systemctl is-active avahi-daemon`. Throughout the outage
avahi was running perfectly, faithfully publishing the wrong address. **A
liveness check on the component that is misbehaving correctly is worth nothing.**

### The check that closes it

`check_homekit_advertise.sh`, `*/15` on dockassist. One invariant:

> Every `_hap._tcp` record advertising a TCP port this host is listening on must
> resolve to an address this host currently holds on an interface whose
> operstate is up.

**Two local facts compared against each other — deliberately no ping, no TCP
connect, no probe of anything remote.** That is the `wifi_reconnect.sh` lesson
applied: a check whose healthy path depends on something answering is a check
that invents outages.

🔴 **The detail the whole thing turns on: operstate, not `IFF_UP`.** A bridge
with no members reports `<NO-CARRIER,BROADCAST,MULTICAST,UP> ... state DOWN` —
the flag is set, the link is dead. `ip link show up`, `ip addr show up` and
plain `ip addr show scope global` all include it, so **any of them as the truth
set would have called the Sep 1 state healthy** and the check would have been
green through the exact outage it exists for. Only the `state UP` field
separates a live interface from a carcass that still owns an address.

⚠️ **Second trap, found only by capturing real output:** `avahi-browse -rpt`
rows marked `IPv6` carry the **IPv4** address. The protocol column is the browse
family, not the address family. A parser written from the field names is wrong.

**Absence is reported, not paged.** "HA is advertising nothing" needs a measured
baseline before it earns a threshold — the same discipline that made
`check_presence_health.sh` measure 7 days before picking 18 h. A 15-second
multicast browse can legitimately come back empty; guessing here buys a check
that pages on luck. **Reopen if HA is ever found silently not advertising and
nothing caught it** — that is the event, not a number.

**Recheck is bounded and only applies when the check already looks bad**,
mirroring `check_services`. A just-restarted bridge can be represented by its
pre-restart record for one sample. A bridge still wrong after 3 checks over 30 s
fails exactly as it would have on the first — retry must not become a way of
never reporting.

### How it was verified

- 17 assertions in `tests/unit/homekit_advertise_test.sh`, under `sh` and `dash`;
  full unit suite 13/13.
- **Healthy path run by hand on dockassist before it was given a cron** — 3
  bridges green, HomePod and Tado bridge correctly ignored as not-ours.
- **Failure forced on the host against real avahi**: `avahi-publish -a -R
  fake-hap.local 172.17.0.1` plus a `_hap._tcp` service on port 8123 (a port the
  host listens on, so the record counts as ours). The check fired, named the
  record, survived the full 30 s recheck window, and went green the moment the
  fake was withdrawn.

📌 **Not verified: behaviour across a real reboot.** The mechanism is
deterministic — an address that does not exist cannot be chosen — but the boot
path itself is untested. The next reboot of dockassist for any reason is the
confirmation.

🐛 **Also fixed in passing:** `avahi-utils` was hand-installed on dockassist and
is now declared in the role. Same undeclared-dependency shape as TODO item 1c.

## 2026-09-06 — the nightly backup's heat, and the wear argument that did not survive arithmetic

**The 03:00 `vzdump` job is capped at 100 MiB/s** (`/etc/vzdump.conf`, codified in
`roles/platform/proxmox`), and ZFS compression is off on the backup dataset.
Measured A/B on cwwk, three runs ~2 h apart with KSM off and the door untouched.

**Why: it cuts time above 80 C by 8x** — 125 s uncapped, 15 s capped — at the cost
of an 11-minute job instead of 4. That is headroom against the failure mode that
actually bites this box: 2026-08-29's CRITICAL night happened when the backup's
thermal demand met degraded airflow.

📌 **The peak barely moved: 86 → 85 C.** The mechanism is *time at temperature*,
not maximum temperature. An earlier prediction in-session that the cap would lower
the peak was wrong; do not reason from it.

🔴 **Do not tune this by throttle-event count.** Two runs with **identical**
settings scored **48 and 79**. Single-run resolution is ~±30 events, so anything
finer than this is below the instrument's noise floor. Time-above-80 C is the
usable metric.

🔴 **The long-term-wear argument for backing up less often is dead — it was off by
about two orders of magnitude.** Arrhenius over the full day (Ea swept 0.5–0.9 eV,
ranking stable across the range): the backup runs 1.8–2.8x idle wear rate but for
12 minutes, so it adds **0.6–1.4% to a day**, and moving nightly → weekly would
save **0.5–2.1% of a week**. cwwk idles at 53 C for 99.2% of its life and that
floor dominates everything. **If long-term wear is the goal, the lever is the idle
temperature — the vent-sizing project — not the backup.** Stage 2 (weekly images)
was proposed on thermal grounds in this session and **withdrawn on this
arithmetic**; Ignacio declined it separately on storage grounds (261 G used, 120 G
free, steady-state under `keep-daily=15`). Do not re-propose it as a thermal fix.

⚠️ **`/etc/vzdump.conf` is the single source of truth, and that is load-bearing.**
PVE merges it as *defaults* — `PVE::VZDump::read_vzdump_defaults`, applied only for
keys the job does not define — so a per-job `bwlimit` set through the web GUI
**silently wins** and would make edits to the file look like no-ops. The role
therefore strips `bwlimit` from every `/cluster/backup` job. A GUI edit re-creates
the trap.

📂 **`save_temps.sh` retention 2160 → 7200 lines (~3 → ~10 days).** The question
"is the nightly load acceptable?" needs a week of backup windows, and the 3-day
buffer would have discarded days 1–4 before the question could be asked — the same
failure the `speed_history.csv` note in TODO item 1d already records.

🔴 **`site.yml` does not deploy the `platform/proxmox` role — found while deploying
this.** `site.yml` imports `platform/proxmox.yml`, which contains *only* the ZFS ARC
tasks; the role itself is included solely by `deploy_monitoring.yml` (static
`roles:`, so play-level tags do propagate there). A
`site.yml --limit cwwk --tags proxmox,backup,thermal` run reported `ok=28 changed=4`
— a healthy-looking recap whose four changes were all unrelated baseline tasks, with
**zero** of the role's tasks selected. The same command against
`deploy_monitoring.yml` selected 52. **Everything in `roles/platform/proxmox`
— `save_temps.sh`, `cwwk-power-tuning.service`, the backup crons — deploys only via
`deploy_monitoring.yml`.** Another instance of the recurring lesson: count what a
run actually touched, never trust a non-zero `changed`.

**Left open as [TODO item 35](../TODO.md):** the alert thresholds. `THROTTLE_WARN=20`
sits *inside* the 9–79 spread of the accepted nightly event and `TEMP_WARN=85` sits
inside its 85–89 C peak band, so both fire at random on a known, accepted
condition. `THROTTLE_CRIT=500` is sound (the real bad night scored 4,017 — 50x
separation) and stays. Deliberately **not** changed without a week of data, because
a threshold change that merely stops alerts is indistinguishable from one that
breaks the check.

## 2026-09-05 — the speedtest that measured too much, and three false greens

**Items 1c and 22 closed; 18 and 1d shipped but deliberately still open.**

### What changed

**The speedtest was oversampled against the action it could prompt.** It ran
5 tests every 6 hours — 20 saturation runs a day, ~25 GB and ~26 min/day of
fully saturated link — to answer "is Odido still delivering ~900 Mbps?", whose
only action is phoning the ISP. That is a monthly-scale question. Now 3 tests
twice daily, and moved off `0 */6`, which had been firing the job at the single
most congested minute in dockassist's crontab: at `:00` it started alongside
**nine** other cron entries and then immediately saturated the NIC.

*We chose the reduction over `ethtool -K` because the queue self-recovers, so a
driver workaround would suppress the symptom and leave nothing to observe.* The
cut is therefore the experiment: if the stalls stop, load was the cause and the
schedule is also the fix; if they persist at 6 runs/day, the hypothesis is dead.
Run duration already fell 371 s → 190 s — ~74% less NIC exposure, which is the
quantity the stalls actually track.

**1c — the binary nothing installed.** `internet_speed_monitor` needed Ookla's
`speedtest` and no play put it there; it had been placed by hand. Worse, the
name is ambiguous: Debian's unrelated `speedtest-cli` ships the same
`/usr/bin/speedtest`, prints plausible Mbps, and accepts none of the same flags.
The install now purges the impostor **and** the monitor re-asserts the binary's
identity at every run — *because an install-time guarantee does not survive
someone apt-installing the impostor next week.*

**1d — the VPN path, measured for the first time.** dockassist measures direct
at `:07`, agent-lxc measures through Mullvad at `:14`, and
`compare_speed_paths.sh` owns the comparison at `:20`. Two hosts each checking
their own absolute thresholds is not a comparison; it is two absolute checks,
which 1d had already rejected.

**22 — `agent_read` returned gzip bytes for rotated logs.** Now decompresses,
and **refuses loudly** when it cannot rather than emitting bytes a `grep` reads
as "nothing found". Rolled out to all seven Debian hosts and forced on each with
a real `.gz`. *opnsense was never affected* — the task is gated
`os_family == "debian"`, so the helper has never existed there.

### The decisions worth keeping

**A ratio cannot detect a tunnel that has vanished.** If Mullvad drops,
agent-lxc keeps measuring — it just measures the direct line. Throughput goes
**up**, the ratio moves toward **1.0**, and every speed-based check reads a gone
tunnel as a healthy one; the regression test pins this with a fixture whose
ratio is **1.0002**. So the headline alert is the **egress address**, not the
ratio: binary, certain, and needing no baseline. Whenever a check compares two
things to infer one is working, ask what the reading looks like if that thing
stops existing rather than merely degrading.

**The ratio alert is deferred, not forgotten.** Two samples 17 days apart (94%,
99%) cannot set a threshold, and a single 3-test run spread 935.01 / 938.16 /
908.66 Mbps — a ~3% noise floor those two points could never have shown. A loose
absolute floor ships instead. `speed_comparison_min_ratio` is the one variable
that turns the real alert on, and the test pins both halves: a 0.32 ratio stays
silent by default, and setting the variable makes the same input alert.

**Durable records do not live in rotating logs.** The first plan was to read a
fortnight of ratios back out of the monitoring logs. logrotate is
`{{ logs_dir }}/*.log` · `daily` · `rotate 7` · `compress` — seven days, six of
them gzipped, so the answer would have been ~one readable day. Records now go
beside the logs as `.json`/`.csv`, deliberately outside that glob, with a
warning left at the glob itself.

**A sample count sets failure tolerance, not just cost.** The first sizing cut
was `--tests=2`. The monitor exits 2 unless *two* tests succeed, so that
tolerates **zero** transient failures — one flaky test and it pages. Caught by
writing the test before trusting the number; the test now reads the production
value from `group_vars` so it cannot drift back.

### Three green results that covered nothing

All in one rollout, all of which read as success:

- **`--tags agent_access` filtered out all fifteen of the role's tasks.** The
  tag sat on the `include_role` and inner tasks do not inherit it, so the run
  reported `ok=2 changed=0` across seven hosts. Fixed with `apply: tags:` —
  the same run now executes 15 tasks.
- **`--limit unifi` matched no host at all.** The inventory key is `unifi-lxc`;
  `unifi` is only its `ansible_host`. It vanished from the recap without an
  error. **Count the hosts in the recap against the hosts you named.**
- **A "looks like text" check called 6 of 7 decompressed files binary.** These
  logs carry ANSI colour codes and `ESC` is not in `[:print:]`. Assert the
  property that *defines* the transformation — gzip magic — not one that
  correlates with it.

### Also closed

**A security review of three flagged findings.** Two were false positives:
every "unencrypted outbound connection" resolves to `https://` through a Jinja
`default()` the scanner cannot evaluate, and **no override anywhere in the
inventory sets one to `http://`**. Four of the five fetch sites already asserted
`^https://`; the fifth — `provision_agent_lxc.yml`, whose payload becomes an
`authorized_keys` file — did not, and now does. *An inconsistently applied rule
reads as a coincidence rather than a rule.*

The third was real: `actions/checkout` persisted the `GITHUB_TOKEN` into
`.git/config` where every later step could read it, in a job that only lints.
Now `persist-credentials: false`, plus an explicit `permissions: contents: read`
so a change to the repo-wide default cannot silently widen it.

**Item 19 turned out to have been undeployed for twelve days** — merged
2026-08-24, with both `TODO.md` and the dashboard claiming otherwise, and it
surfaced only because an unrelated `agent_access` run reported it `changed`.
📌 *"On `main`" is not a state this fleet has; `changed=0` against the host is.*

### What stayed open, and why

**18** is deployed and is now an experiment — the next stall count is the
result, and ~11 h of quiet proves nothing (0.3 expected events). **1d** measures
and records but does not alert on the ratio until there is enough data to set a
threshold honestly. **19** keeps one unforced branch: the "key absent" message
was reworded and never executed, and forcing it means mutating the live HA
secrets file.

---

## 2026-09-02 — three findings that were never tasks, parked with their reopen conditions

**Decided: a fault that is diagnosed, has no acceptable fix, and is not
currently hurting is knowledge — not work. It leaves the queue and keeps its
exclusions.** TODO items 27, 29 and 30 were each investigated to a real
mechanism and each ended with nothing worth building. Left in a pick-up queue
they cost a re-read every time and invited a future session to re-derive the
measurement; the value in them is the list of causes already ruled out, and that
belongs here.

⚠️ **The trap this closes: none of the three can be settled by asking "how often
does it fail?"** Each is intermittent, and the only sample available for item 30
spans a holiday period, so any rate computed from it measures absence from the
house. **Measuring these harder does not change what gets done about them** —
the action is identical whether the rate is high or low, which is what makes
them notes rather than tasks. Reopen on a complaint, not on a number.

📌 **Ranking consequence:** the queue drops from 25 ranked slots to 22, and
**item 31 (PMF on the IoT SSID) moves to №2** behind item 18.

### AirPlay to Baño from the VPN SSID is racy (was TODO item 30)

The family uses the default (VPN) SSID on VLAN 80; Baño is on VLAN 20. Bar is
rock solid for guests.

**Mechanism, from two packet captures:** Baño sends PTP before the phone has
bound its PTP socket; the phone answers `ICMP port 319/320 unreachable`, the
control connection is RST, the client retries. Sometimes a retry lands in the
right order. 8 attempts / **1** reached audio over 29 Aug 18:24 → 30 Aug 16:52,
and **that one success needed 16 control connections** to get there.

**The 17:15 capture caught a failure and its successful retry back to back**, which
is the whole mechanism in six lines:

```
17:16:23.333  Baño → phone   PTP starts (unicast, 319/320)
17:16:23.341  phone → Baño   ICMP port 320 unreachable
17:16:23.509  phone → Baño   ICMP port 319 unreachable   ← ×5
17:16:23.607  phone → Baño   phone finally starts its OWN PTP
17:16:24.235  phone → Baño   TCP RST — control connection torn down
17:16:30.094  phone → Baño   audio flows, 230 pkts, 1422 B  ← retry works
```

🔴 **Rebooting Baño looked like a fix and was not.** 2-of-2 in the 50 minutes
afterwards, with 1435 large UDP packets of real streaming in the capture — but
the same ICMP-then-RST sequence fired again at 17:41:03, right after the boot.
**2-of-2 over 50 minutes is not a baseline** against a prior rate of 1-in-8
over 24 h.

⚠️ **Do not confuse this with the firewall gap fixed the same day** — see
*"an allowlist entry that was hiding a firewall gap"* below. That one was
`dockassist` → HomePod on a negotiated ephemeral port, and its floating rule is
scoped to **source `10.30.100.100` only**, so it cannot have changed anything on
the phone path. Two AirPlay faults were live at once and only one was fixed;
that is why this one reads as resolved when it is not.

**Eliminated by measurement — do not re-test:** firewall rules (0 blocked
packets, ever), IPv6 (see below), PTP-multicast (PTP runs *unicast* and crosses
fine), VPN policy routing (`USED_LAN_NETS` = `10.30.0.0/16`), low TTL (the only
TTL-1 packets are IGMP reports, correctly so).

**Refused, do not re-propose:** firewall rules, `igmpproxy`, UDP relays. Nothing
is blocked and unicast UDP crosses fine.

*Reopen when:* someone says AirPlay to Baño is unreliable again. Then classify
phone ↔ `Music_Players` flows in the OPNsense filter log into sessions and
report "N of M reached audio (UDP)", covering hifipi (`10.30.40.100`) as well as
Baño; and capture (`vlan0.20`, host `10.30.20.52`) to see whether the
ICMP-then-RST sequence repeats. If it does, **routed AirPlay to this HomePod is
inherently racy and the fix is topological, not a rule** — same VLAN for the
phones and the HomePod, or accept it.

### The mDNS repeater reflects unroutable IPv6 (was TODO item 29)

The repeater runs on all five VLANs and forwards records verbatim, so Baño's
record reaches VLAN 80 advertising a link-local `fe80::` and two ULAs that
VLAN 80 cannot reach — OPNsense carries no IPv6 routing. A *forced* connect to
the link-local **hangs 75 s** (the client treats `fe80::` as on-link and sends
neighbour solicitations into the void); the ULA fails instantly.

**Measured from the laptop on VLAN 80, and the asymmetry is the point:** the usable
IPv4 address connects on port 7000 in **~10 ms**; the ULA fails **instantly** with
`No route to host`; the link-local **hangs 75 s**, and `-w 6` does not bound it. A
client treats `fe80::` as on-link on whichever interface it arrived on, so it never
consults a routing table.

⚠️ **Never verified: that iOS actually sinks the full 75 s.** Happy Eyeballs should
fall back in a few hundred ms, and the measurement above was taken from a laptop
with a *forced* connect. Confirming it would need a capture on the phone's VLAN
while a failure is happening — which is exactly the work this parking decision says
not to do until a real client is seen stalling.

🔴 **Measured NOT to be the cause of anything observed.** Every real phone→Baño
flow on 30 Aug was IPv4 — Happy Eyeballs falls back. Latent defect only.

**Refused, do not re-propose:** adding IPv6 routing to OPNsense for this.

*Reopen when:* a capture shows a real client stalling on the reflected
link-local. The fix would then be narrowing the mDNS repeater's interface list
so Baño's records are not pushed onto VLANs that cannot route to it.

### The floor lamp drops off Wi-Fi (was TODO item 27)

`light.floor_lamp_new` — Shelly Duo Bulb G3 `48f6eebd40d4`, `10.30.100.238` on
VLAN 100 — loses its RPC session and takes its five entities `unavailable` with
it. Four occurrences in the retained HA log: 2026-08-17 01:53 and 02:34,
2026-08-18 10:53, 2026-08-29 23:07. Every one self-recovered; only the last
outran the 15-minute grace and paged #home-alerts (23:30, exit 5). Signature is
always the same pair — `aioshelly.rpc_device.wsrpc: Invalid Message from host
10.30.100.238:80` then `Error fetching … while reconnecting`.

✅ **One thing about this lamp was fixed and is not parked:** `initial_state` was
`"on"`, so every reboot lit it regardless of prior state — which is why it sat at
4% all night with nobody asking. Now `restore_last` (`cfg_rev` 51 → 52, checked
against the official CCT docs before writing), so a night-time reboot is invisible
instead of illuminating an empty room. **The drops themselves are what is parked.**

📌 **Do not touch `ha_entity_health_grace_seconds` for this.** The 29 Aug outage
lasted ~30 minutes; 15 minutes is the correct window and it worked. This is a
device fault, not a threshold problem, and nothing else in HA logged a single
line in the same 90 minutes — the network was fine.

**Refused, do not re-propose:** widening any grace window; flashing
`2.0.1-beta1` (firmware is 2.0.0 and the beta is the only thing on offer — do
not put a beta on it to chase log lines); reasoning from `sys.reset_reason`,
whose value mapping Shelly does not document. Context already settled is in
*"the floor lamp that switched itself on, and an alert that was simply true"*
below — three entries share that date, so match the title, not the date.

*Reopen when:* a fifth drop happens, or a longer one. Confirm there **is** a new
event before anything else:

```
ssh dockassist-agent "sudo docker logs --since <date> home-assistant 2>&1 \
  | grep -E '48f6eebd40d4|10\.30\.100\.238'"
```

No new pair of lines means nothing to do. If there is one: RSSI was −58 on ch 1
with roam `rssi_thr` −80 (healthy) on 30 Aug, so re-measure it and suspect the
AP or DHCP before the bulb.

---

## 2026-09-01 — vinylstreamer's wifi lockout: every software layer excluded, and parked

**Decided: accept the plug as permanent remediation, because the fault is below
everything software can reach.** Not "gave up" — each layer was excluded by
direct test, in order, over five days.

The host stays fully running and drops off wifi. NetworkManager times out
mid-association (`ASSOC-REJECT status_code=16`, all-zero BSSID — no AP ever
answered), misreads that as missing credentials *one line after logging that
secrets exist*, and lands on `failed (reason 'no-secrets')` — a reason meaning
"a human must intervene". It then emits nothing at all: 28 minutes of silence on
2026-08-24, ~22 hours on 08-23.

**What was tried, and what each attempt proved:**

| Attempt | Result |
|---|---|
| `connection.autoconnect-retries=0` | **Disproven.** Verified in effect via `NetworkManager --print-config`; the host gave up anyway. A `no-secrets` failure appears to *block* autoconnect rather than exhaust a counter, and a counter cannot reach a block |
| `802-11-wireless.powersave=2` | **Helped, did not fix.** Took the fault from roughly 4-hourly to roughly daily, for a measured **+0.049 W** (+3.3%, ≈0.43 kWh/yr). Kept |
| `nmcli con up` (ladder layer 1) | Tried, failed |
| interface bounce (layer 2) | Tried, failed |
| **`brcmfmac` reload (layer 3)** | **Ran for real on 08-30 and failed** — `rmmod brcmfmac_wcc: ok / rmmod brcmfmac: ok / modprobe brcmfmac: ok`, and the radio still would not associate |

Only removing power clears it. **So the fault sits below NetworkManager, below
the link layer, and below the driver** — the on-board Broadcom radio or its
firmware reaches a state that a cold start resets and a software reload does not.

⚠️ **The 08-29 verdict was void and nearly became the conclusion.** The ladder
reported "all three layers failed", but `brcmfmac` is held by `brcmfmac_wcc`, so
`modprobe -r brcmfmac` failed with *module in use* — and the error was swallowed.
The tell was that the journal for that window contained **no brcmfmac lines at
all**. Layer 3 now removes the dependent first and reports every step. *A layer
that cannot run must never be mistaken for a layer that ran and did not help.*

**Ruled out along the way:** an AP or VLAN-wide event — HA drove the Shelly plug
(wifi, same VLAN, same AP) while vinylstreamer was off-network, and wired
dockassist saw nothing.

**What stays, and why:**
- **The plug watchdog is now load-bearing, not a backstop.** It is the only thing
  that recovers this host. Its 15-minute threshold and 1 h cooldown are
  production settings.
- **`powersave=2`** — measurably free, and it cut the frequency several-fold.
- **`wifi_reconnect.sh`** (`*/5`) — it can no longer recover anything, but its
  per-layer reporting is what produced this verdict and is what would show the
  fault changing shape.

📌 **The one untried avenue is hardware: swap in a newer Pi.** Spares are on
hand. A Pi 4/5 has a different wireless chain and the option of wired, so it
replaces the failing part rather than nursing it. **Keep everything else
identical — same SSID, same position, same `powersave=2` — so the radio is the
only variable.** If the fault stops, that confirms the on-board radio; if it
does *not*, that is the more interesting result and points at the AP or the
environment instead.

🔴 **Do not give `wifi_reconnect.sh` a reachability-based health check.** An
early version pinged the VLAN 100 gateway, which by firewall policy answers no
ICMP from inside that VLAN — while answering normally from every other VLAN, so
it looked entirely sound tested from a laptop. On cron it reloaded the wifi
driver every two minutes against a perfectly healthy radio until the host fell
over. Health is judged from local facts only.

🔴 **Reading `wifi_reconnect.log` for evidence: decompress the rotations.**
`agent_read` returns raw gzip bytes, so grep over a `.gz` returns 0 matches and
reads as "it never happened". That produced a false negative twice, including
once on this very question (`ladder_starts: 0` in the live log while both runs
sat in a rotated file). Tracked as item 22.

---

## 2026-09-01 — the health check that pages the whole fleet on the 1st of every month

Six hosts paged between 00:02 and 00:32 — unifi, cobra, dockassist, hifipi, cwwk,
agent-lxc — every one otherwise green, every one failing the same line:
`No upgrade activity found in logs - ACTION REQUIRED`.

`check_auto_upgrades` measured upgrade freshness by grepping only the **live**
`unattended-upgrades.log`. Debian rotates that log **`monthly`**
(`rotate 6, compress`), so on the 1st it is an empty file from just after midnight
until `apt-daily-upgrade.timer` fires at ~06:00–07:00. Every host whose `2-59/15`
health check lands in that window reports a fault it does not have.

**Fixed by falling back to the newest rotated log (`.1`, then `.1.gz`) when the live
one has no run line yet.** The alternative — widening the window or dropping the
check — would have silenced a probe that still has a job to do. The recovered date
is still parsed and still measured against `STALE_DAYS`, so a host that genuinely
stopped upgrading last month still reads ~30 days and still fails. Only the rotation
window stops lying.

### Three investigations, one cause, and all three wrong about the cadence

The fleet agent investigated **three of the six hosts separately** — unifi $0.44,
cobra $0.33, dockassist $0.22 — and reached the same non-conclusion three times, at
**$0.99**. The other three alerted after those ran and got no investigation at all,
so the spend did not even buy coverage.

🔴 **All three summaries said the rotation was *nightly*** and framed the fix as
stopping a daily recurrence. The config says `monthly`, and the `.gz` files are
dated the 30th/31st of each month. That is not a detail: a nightly annoyance would
have been caught by watching for a week, and this would have "self-cleared" every
morning while returning on the 1st of every month. **Reading one config file changed
the item's whole shape.** An investigation summary is a hypothesis with a price tag,
not a measurement — verify the single fact its recommendation turns on.

### Verified against the live fault, not a fixture

`tests/unit/auto_upgrades_rotation_test.sh` pins both halves — the rotation window
must cost nothing, and a 40-day-old run must still be `ACTION REQUIRED`. Run against
the *pre-patch* script it goes red on exactly the production line, under macOS `sh`
and under Debian `dash` on cwwk.

The stronger proof came from the clock: the deploy landed at ~00:55, while the live
log was **still 0 bytes** on every host. So the fix was exercised against the real
fault condition rather than a fixture — cwwk, dockassist and hifipi each reported a
green `Last upgrade: 2026-08-31`, and `system_health_check.sh` exits **0 on all seven
Debian hosts**.

📌 **Deployed with `--tags scripts --limit debian_hosts`, not the untagged playbook.**
Untagged, `deploy_monitoring.yml` also runs the full `platform/proxmox` and
`platform/opnsense` roles and imports SMART monitoring — a whole platform role against
the internet SPOF to ship a one-line change to a Debian shell script. The narrowed run
touched one file per host and nothing else; `changed=0` on the second pass.

📌 Also corrected: the comment at `system_health_check.sh:953` claimed the
infrastructure user "is not in `adm` on any host bootstrap created". Stale —
`debian_baseline.yml:58` puts the primary user in `adm`, verified on cwwk, cobra,
dockassist and hifipi. The permission-warning branch it justifies is dead code on
those hosts.

## 2026-08-31 — the VFIO residue that was left on purpose, and the reason it was left was wrong

**Decided:** the two VFIO lines cwwk logs once per host boot are now excluded
too — `vfio-pci <BDF>: enabling device (NNNN -> NNNN)` and
`VFIO - User Level meta-driver version: N.N` — **because** the reason given on
2026-08-19 for leaving them was factually wrong, not merely a cost call.

That entry reasoned: *"they are logged once per module load, so their timestamps
are stable, their md5s dedup correctly, and they were already in cwwk's state
file."* The first half is false. `dmesg -T` renders wall-clock timestamps at
**read** time from a ring buffer that is emptied by a reboot, so after every
boot those lines carry new timestamps, hash to new signatures, and dedup cannot
suppress them. Being in the state file was a property of that boot only. The
reboot on 2026-08-30 23:51 paged, exactly as the mechanism requires — and
`last -x reboot` shows four reboots in the preceding three weeks, so the
"one alert per host reboot" this was traded for was not the rare event the
trade assumed.

**Refused, again and deliberately: do not fix this in the dedup.** Hashing the
line with its timestamp stripped would silence every boot-time message forever,
including a passthrough fault that recurs after a reboot — which is precisely
the failure this check exists to catch. The dedup is correct: a new boot's
messages genuinely are new events. Excluding named benign lines stays the only
sanctioned lever, per the rule this same check established
([2026-08-19](#2026-08-19--exclude-the-benign-line-never-the-pattern-cwwks-vfio-false-positive)):
*exclude the benign line, never the pattern.*

Both new patterns are end-of-line anchored, so a bind that fails
(`enabling device (0002 -> 0003) failed`) still alerts.

**Proven by forcing the failure on cwwk**, against real `dmesg` (1,116 lines)
with a **fresh** state file, so dedup could not account for any silence:

| injected line | exit |
|---|---|
| *(none — real buffer incl. both boot lines)* | `0` OK |
| `vfio-pci 0000:01:00.0: Failed to reset device` | `1` WARNING |
| `vfio-pci 0000:01:00.0: enabling device (0002 -> 0003) failed` | `1` WARNING |
| `vfio-pci 0000:03:00.0: DMAR: DMA fault` | `1` WARNING |
| `VFIO - User Level meta-driver version: 0.3 (tainted)` | `1` WARNING |
| the three benign forms, at fresh timestamps | `0` OK |

The deployed copy was then confirmed byte-identical to the repo
(`58645a0aa18234151f72f027e821af74`) and re-run as the cron user with a fresh
state file: exit `0`. `tests/unit/kernel_vfio_benign_test.sh` went 8 → 12
assertions and was confirmed **red against the pre-fix script** first.

🔴 **The lesson is about the shape of the argument, not VFIO.** The 2026-08-19
session enumerated the input space correctly — four distinct line forms — then
declined to act on two of them on the strength of a mechanism it had not
tested. It had *already been burned that same session* by a fixture that went
green while the host failed. Enumerating an input is not the same as verifying
what it does: the two lines were seen, named in the write-up, and reasoned
about, and the reasoning was still wrong. **If a line is inside the pattern and
you are choosing not to exclude it, the claim "it dedups correctly" is a
prediction — force the condition (here: reboot, or empty the state file) and
watch it.**

---
## 2026-09-01 — a redaction that was applied once and not seven times

Found by the adversarial docs review, not by a fault. A household member's first
name had been redacted from `docs/NETWORK.md` when the wireless table moved to
`docs/local/`, but the same name was still tracked in seven other places as Home
Assistant entity IDs.

🎯 **The exposure was mild; the inconsistency was the defect.** A redaction applied
in one file and not elsewhere reads as an *accident* rather than a policy — which is
precisely the impression the disclosure-tiering rule exists to prevent. For a public
repo whose author's profession is security, looking careless costs more than the
first name did.

**Split by whether the value could actually move.** The three `ha_secondary_*`
entries in `group_vars/all/main.yml` are indirection points — the role defaults were
already generic placeholders — so their values went into the vault with no
downstream effect. The entity-ID globs in `group_vars/homeassistant.yml` are not:
changing them means renaming entities in Home Assistant's registry on a live system,
which is real risk for a first name that is already only an entity id. **They stay,
and now carry a comment saying the asymmetry is a judgement call rather than an
oversight** — an undocumented exception is what made this a finding in the first
place.

Also: the `ARCHITECTURE_DECISIONS` mention now describes the presence-sensor pattern
instead of naming a person, and `docs/reference/zyxel-xgs1250-12.cfg` no longer
carries the switch's own MAC as its MST region name (recorded in `docs/local/`; a
factory-reset switch generates its own, so recovery never needed it). Item 33's own
text was written without the name — an item describing a redaction should not
reintroduce it.

✅ **Verified, and the first verification was incomplete.** The vault round-tripped
39 → 42 keys; the three variables resolved to byte-identical strings before and
after under `connection: local`, so no consuming template could render differently
and the HA `unique_id` was unchanged; `groups.yaml.j2` was rendered locally and
still emitted the right `person.` entity. Then `--tags config --check --diff` came
back `changed=0` with zero diff hunks.

📌 **That last run did not cover everything, and nearly closed the item early.** The
lovelace mobile dashboard also consumes both variables, and it is tagged `dashboard`,
not `config` — so the passing run had never touched it. A second run with
`--tags dashboard` was needed, and also returned `changed=0` with the
*Deploy mobile dashboard configuration* task confirmed reached. **A green check only
covers the tasks its tag selects; confirm the tag reaches every consumer before
reading `changed=0` as proof.**

## 2026-09-01 — laptop-loss recovery closed out, and read_agent finally written down

Follow-on from the docs audit. Every residual raised that day is now either closed
or correctly reclassified.

**Credentials — closed.** The GitHub account that fleet SSH depends on carries
several independent factors, including two hardware tokens stored separately and a
third in another country. The age secret key and the vault password each gained a
second home in a backup password manager, and **both managers unlock from memory**,
so the redundancy is real rather than circular — the "backup that depends on the
thing it backs up" failure does not apply. That removed the one irreversible loss in
the estate: losing the Apple account and the laptop together no longer makes every
age-encrypted backup permanently undecryptable.

**OPNsense — the settled rule, applied.** No re-litigation: config.xml wins, verified
against `auth.inc` and live-tested. What had not been written down was the
*consequence for recovery*. `/usr/local/bin/update_keys` is deployed there (that task
has no OS gate) but `sshd` is never wired to it, so there is **no live GitHub lookup
on OPNsense**. A new laptop's key must be pasted into the UI, where `config.xml`
keeps it — pushing it with Ansible writes to a file the platform regenerates.
Confirmed the key is in the UI field. 📌 **Being able to SSH in does not prove that**:
a key sitting only in `~/.ssh/authorized_keys` authenticates identically until the
next config apply removes it. The discriminator is the UI field.

**`read_agent` porting — the actual gap.** The recovery doc said the key was
"disposable: re-create it and re-run agent_access.yml", which was true and
incomplete: it omitted the step that matters, which is putting the **public** key
into the vault. Regenerating the file locally changes nothing on the hosts. Now
documented properly, along with two facts that were nowhere: there are **two
independent read_agent keys**, and the agent-lxc one lives on CT 103 — so **losing
the laptop does not interrupt the fleet sweep**, only the operator's own unattended
SSH. The private key stays un-backed-up on purpose: it is passphrase-free, so any
copy in a sync or backup would be a standing fleet credential outside the vault.
Re-issuing is cheaper than storing it.

**Dropped as over-weighted:** `~/.claude/plans/` being outside iCloud. It holds plans
for unstarted work — losing it costs re-thinking, not recovery. The residue is repo
hygiene (item 11 cites a file not in the repo), not a recovery concern.

## 2026-09-01 — the docs audit, and the recovery path that already existed

Second and third halves of the item-24 session: once the disclosure tiering moved
operational detail out of the public repo, two questions followed — *does the rest of
the documentation hold up to the same scrutiny*, and *if some data now lives outside
git, how is it recovered*.

### The audit found something worse than a disclosure

**`docs/AGENT_ACCESS.md` and `ARCHITECTURE_DECISIONS.md` both claimed the `read_agent`
SSH key was passphrase-encrypted, with the passphrase in `vault_agent_ssh_passphrase`.
Neither was true.** The variable was referenced in six documentation locations and
consumed by **zero** playbooks, templates or tasks. Verified empirically:
`ssh-keygen -y -P "" -f ~/.ssh/read_agent_ed25519` succeeds — the key has no passphrase.

🔴 **For a public repo belonging to a security professional, a doc that overstates a
control is a worse defect than one that discloses too much.** A reader — or a future
session — plans around a protection that is not there. The claim is now corrected
*in place with a note saying it was wrong*, rather than quietly deleted, and replaced
with the four controls that do exist and are verifiable: `from=` pinning, the forced
`ssh_alert.sh` command that Slack-alerts every connection, read-only sudo, and a locked
password with no privileged groups. The design was always sound; only the description
was wrong. `CLAUDE.md` had it right all along ("passphrase-free"), which is what
surfaced the contradiction.

Also corrected: `from=` is documented as a single control-machine IP but is really
`10.30.0.0/16` (blast-radius limit, not an identity check — narrowing it is item 12);
`IdentityAgent SSH_AUTH_SOCK` is actually `IdentityAgent none`; **Secretive → this
estate's own `touchid-agent`** across four files, which had left the repo crediting a
third-party tool instead of the operator's own published one; two broken anchors
(GitHub does not support kramdown `{#id}` syntax) and a relative link off by one
directory level. `README.md`'s index listed 4 of 11 docs and omitted `NETWORK.md`, the
best document in the tree — it is now a complete table with `NETWORK.md` as the stated
entry point.

### Losing the laptop was never a lockout — nothing said so

The worry was concrete: Secure-Enclave keys are hardware-bound and non-exportable, so
a dead Mac reads like a locked-out fleet. **It is not, and the reason was already built
and simply undocumented.** `ssh_hardening.yml` deploys `/usr/local/bin/update_keys`
(`curl -sf https://github.com/<profile>.keys`) wired as `AuthorizedKeysCommand` — a
**live lookup at every authentication**, not a bootstrap snapshot. New laptop, enrol one
key at GitHub, every host accepts it.

✅ **Verified wired on all six Linux hosts** (`sudo sshd -T | grep -i
authorizedkeyscommand`) rather than assumed from the playbook — the mechanism existing
in source and being live on a host are different facts.

⚠️ **The mechanism lives in `templates/debian/sshd_config.j2` at the repository root,
not under `ansible/`.** A search scoped to `ansible/` misses it completely and yields
the confident, wrong conclusion that laptop loss means physical recovery of eight hosts.
That happened during this session and is recorded because the next reader will grep the
same way.

📌 **The real single point of failure turned out to be the GitHub account, not the
laptop** — `exclusive: true` from `{{ gh_keys }}` *and* the live `AuthorizedKeysCommand`
both terminate there. So the credential that must survive is the **2FA recovery codes**.
That inversion is the finding; it is now the first residual in item 33.

Also settled: `~/Documents` **does** sync to iCloud, so gitignored `docs/local/` is
untracked but not unbacked — two claims written earlier the same week said the opposite
and were corrected. `brctl status` and `mdls kMDItemIsCloudItem` are the wrong
instruments for checking this; both return nothing even for genuine iCloud files, which
a control test caught before the wrong conclusion was published.

`BACKUP_AND_RECOVERY.md` gained a *Recovering without the laptop* playbook, a
prerequisites table rewritten around *where each thing lives* rather than what it is,
and a laptop-loss row in the quarterly restore-test schedule — the one restore path
never yet exercised.

## 2026-08-30 — the public repo mapped the wireless topology (TODO item 24)

`docs/NETWORK.md` carried a full `SSID → Network → VLAN → L2 isolation → PMF`
table plus a section headed *"The IoT SSID has protected management frames
disabled"*, naming the SSID. The repo is public.

**The distinction that decided the fix.** SSID names are broadcast in beacons and
`pmf_mode` is advertised in RSN capabilities — both are readable by anyone in RF
range, and pretending otherwise would have been theatre. What was *not* remotely
discoverable was the **correlation**: which SSID lands in which VLAN, where L2
isolation is absent, and that the weak-PMF one fronts the segment controlling
heating and mains power. That correlation is what dropped recon from *"be on site
and analyse beacons"* to *"read GitHub"*.

**So: publish the mechanism, move the correlation.** The wireless table and
findings 8 and 9 went to `docs/local/WIRELESS.md` (gitignored). `NETWORK.md` keeps
both findings — mechanism, severity, the "very likely deliberate" caveat, and the
statement that redaction is not the fix — and links to where the identifiers went.
A redaction that leaves only hints would have been the worst of both.

**Generalised into a standing rule** rather than left as a one-off:
[*Disclosure tiering*](../ARCHITECTURE_DECISIONS.md#disclosure-tiering--what-goes-in-a-public-repo),
which asks one question — *does this shorten the path from "be in range" to "know
which weakness to hit"?* — and sorts into tracked / `docs/local/` / vault. It also
gave `docs/local/` (which already held `CONSOLES.md`) a README and a reason to
exist beyond "seemed sensitive". A holistic sweep applied the same rule to
`TODO.md`, `archive/DONE.md` and `ARCHITECTURE_DECISIONS.md`: SSID names replaced
by segment descriptions, the HomePod's MAC moved out. Docs stayed readable — the
segment is what the sentences were actually about.

⚠️ **This narrows future exposure only.** The tables are in git history, in every
clone; GitHub serves the old blobs at their commit SHAs. **No history rewrite was
performed** — that is a separate, explicit decision, now TODO item 32, whose
default is *no*.

📊 **Measured while closing this, and it reframed the whole item.** GitHub's
14-day traffic API returned **222 clones from 85 unique cloners** against **4
views from 1 unique viewer**. Nobody reads this repo in a browser; automation
clones it constantly, and a clone takes the full history. So the old tables are
already out at scale, a rewrite would recover nothing (0 forks notwithstanding) —
*and* every future commit here is pulled by ~85 unique cloners within a
fortnight. That second half is the real reason the tiering rule is worth
keeping.

🔧 **Redaction is not remediation.** The weakness itself — PMF disabled on that
SSID — is untouched and is now **TODO item 31**, ranked above the rewrite
question on purpose. Wireless config was deliberately *not* changed in this
work: enabling PMF needs a check of what fails, and belongs in its own change.

## 2026-08-30 — an allowlist entry that was hiding a firewall gap

`dockassist` (VLAN 100) reached the HomePod on `7000` but was **blocked on the
ephemeral port** pyatv negotiates for the AirPlay event channel, so the
`apple_tv` entry never finished setup — it retried once a minute and stalled HA
`bootstrap` on every restart since ~23 Aug. Cause: the floating AirPlay rules are
**fixed destination ports only** (`5000`/`7000`/`7100`/UDP `3722`), and VLAN 100
is not in the `Trusted_VLANs` allow-all group.

**Fixed** with one floating rule: source `10.30.100.100` only, destination the
**`Music_Players` alias** (so hifipi is covered by the same rule), TCP
`49152–65535`. ⚠️ **Rejected:** adding VLAN 100 to `Trusted_VLANs` — that hands
every IoT device an allow-all to fix one integration.

📌 **The lesson: it had already been silenced.** `media_player.bathroom_2` and
`remote.bathroom_2` were in `ha_entity_health_allowlist` because they were
permanently `unavailable` — which was this bug. **An allowlist entry claims an
entity is expected to be dead; when that claim is wrong it hides a real fault
until someone re-checks it.** Both entries removed once the entities came up.

🐛 **Tag gotcha:** `ha_entity_health_allowlist` is consumed by
`check_ha_entities.sh.j2` under `tags: [homeassistant, monitoring]`.
`--tags config` returns `changed=0` and looks like success.

## 2026-08-30 — the floor lamp that switched itself on, and an alert that was simply true

**The alert:** `check_ha_entities.sh` paged `#home-alerts` at 29 Aug 23:30, exit
5 — five entities of the Shelly Duo Bulb G3 `48f6eebd40d4`
(`light.floor_lamp_new`, `10.30.100.238`, VLAN 100) unavailable past the
15-minute grace. **It was true.** The bulb was gone 23:07 → 23:37, ~30 minutes,
and returned by itself. Signature in the HA log is the same pair every time:
`aioshelly.rpc_device.wsrpc: Invalid Message from host 10.30.100.238:80`, then
`Error fetching … while reconnecting`.

**Decided: change nothing about the check**, **because** the outage was twice
the grace window. Widening `ha_entity_health_grace_seconds` would have turned a
correct alert into a slower correct alert while blunting it for every other
device — the classic trade this repo already refused on 28 Aug for
`light.book_floor_lamp`, where the answer was also the device and not the
threshold. The discriminating evidence was cheap and worth recording: **Home
Assistant logged exactly two lines in the entire 90-minute window, both about
this bulb.** A network or HA-side event cannot be that quiet, so the fault was
localised without touching anything.

**The change that was made is a device default, not repo config.** The bulb's
`CCT.GetConfig` reported `initial_state: "on"`, so *every* reboot switched the
lamp on regardless of prior state — which is why it sat lit at 4% from 23:37
until morning with nobody asking. Set to `restore_last` over
`CCT.SetConfig` (verified against the official CCT docs before writing, not
assumed; `cfg_rev` 51 → 52, `restart_required: false`). **A night-time reboot is
now invisible instead of illuminating an empty room.**

⚠️ **Not concluded, deliberately: whether the bulb wedged or lost power.**
`sys.reset_reason` read `1`, but Shelly does not document that field's value
mapping — the obvious ESP-IDF reading is a guess. Recorded as unresolved rather
than written up as a cause. A future session should not treat `reset_reason` as
meaningful without verifying the mapping first.

📌 **The recurrence is still open as TODO item 27** — four drops in 13 days
(17 Aug ×2, 18 Aug, 29 Aug), all self-healing, and the bar for acting on them is
a fifth, not a hunch.

## 2026-08-30 — CI was red for 11 days with the alarm working perfectly

**The fault:** `ansible-lint.yml` failed on **every push from 18 to 29 Aug** — 22
runs, always the same step (`ShellCheck the test harness`), never any other.
Three findings, introduced with test files added over that window:
`run_unit_tests.sh` checking `$?` after an assignment (SC2181),
`health_maintenance_window.sh` reading `$_uut_status` out of the harness
(SC2154), and `ha_entity_health_test.sh` splitting 200 generated arguments
(SC2046, where the split is the mechanism). Fixed in `0a14ee0`, merged `0e54911`.

**Decided: do not add a local lint gate**, **because** this was never a
detection problem. CI caught the fault on all 22 pushes and emailed every one,
and Ignacio *receives* those emails. Nothing went undetected; nothing went
unsent. A `tests/lint.sh` plus a pre-push hook would have been a 23rd detection
of something already detected 22 times, behind a hook `--no-verify` walks past.
**The broken hop was `notice → act`, and only that hop.**

**So the fix was routing, not detection.** This repo already draws the
distinction in its own vocabulary: `slack_alert` → `#home-alerts` is watched,
`slack_notify` → `#home-logging` is an unwatched firehose. **GitHub's failure
email is `#home-logging`.** A final workflow step now posts a red `main` to
`#home-alerts` (`5e2e5f6`), webhook in a GitHub encrypted secret because the
repo is public.

**Gated to `failure()` on a push to `main`, deliberately.** A red branch is the
author's problem while they are watching it; a red `main` is what went
unnoticed. Alerting on both would turn the one watched channel into a second
`#home-logging` — the exact failure being fixed.

**Verified by forcing it, not by reading YAML.** `3ebfa81` deliberately broke
shellcheck on `main`; run `33280938971` went red and the message reached
`#home-alerts` at 01:26:40 CEST with the right SHA and a resolving run link.
Reverted in `db674fa`, whose green run posted nothing. Both branches observed on
the real runner. The payload is built with `jq` and was checked against a commit
subject carrying quotes, braces, a backslash and a newline — output stayed valid
JSON with exactly the key `text` and no injected key. The commit subject reaches
the script through `env`, never `${{ }}` inside `run`, which on a public repo is
shell injection.

**Two things cost time and are worth not repeating.** The step was first written
one position too early, where `failure()` cannot see the final step fail — a
notifier that would never have fired for a `Validate role structure` failure.
And `- name: Alert #home-alerts …` unquoted: ` #` opens a YAML comment, which
silently truncated the name to `Alert` and turned the rest into a comment
ansible-lint rejected, turning `main` red (`5e2e5f6` → fixed `600e75f`). **A
step-order dump printed `12. Alert` and the truncation was read straight past.**

**Also landed:** `actions/checkout@v4 → v7` and `setup-python@v5 → v7`
(`813a336`), off the deprecated Node 20 runtime — verified against each action's
own `action.yml` rather than assumed, and each major's notes checked for
anything touching this workflow (nothing did).

**Left open, and it needs Ignacio:** the failure email now duplicates the Slack
alert. There is **no API** for that preference — `/user/notification_settings`,
`/settings/notifications` and `/user/preferences/notifications` all 404, so it is
a UI toggle — and it is **global across the 10 repos that have workflows**, not
per-repo. See TODO item 26.

---

## 2026-08-28 — HACS removed, and dockassist proves idempotency for the first time

**Decided:** HACS is gone rather than gated, **because** it was installed,
loaded on every boot, refreshed a 2.6 MB repository catalogue — and had
installed **nothing**. `custom_components/` contained only HACS itself, and its
only entity was `update.hacs_update`.

**What keeping it cost:** three role tasks ran unconditionally on every deploy —
`curl -fsSL https://get.hacs.xyz` then `bash` it — inside the container holding
`secrets.yaml`, the HA monitor token and the Cloudflare tunnel token. Unpinned
remote code execution as root, no checksum, no version pin, re-rolled every run
rather than once at install time.

**Why removal beat gating:** gating means the remote code runs once; removal
means it never runs again, and nothing here used the capability. Reinstalling
deliberately later is cheaper than carrying the path indefinitely.

📌 **It was also why this host could never reach `changed=0`.** Those three
tasks were the permanent `changed=3` on a second run — the repo's own stated
proof of convergence — so dockassist could not demonstrate idempotency at all,
and a genuine unexpected change would have hidden among three expected ones.
**Measured after removal: `changed=0`.** A `wait_for` on port 8123 with a 30 s
delay went too; it existed only to gate the installer.

---

## 2026-08-28 — the container check's self-heal, and the exit code that was an accident

**Decided:** `check_container.sh` no longer attempts self-healing, **because**
the call it made had never once executed and repairing it would have been worse
than deleting it. `source stop_run_ha` was wrong four ways: a bare filename, and
`~/.scripts` is on no PATH anywhere; `source` rather than execute, which would
have imposed the sourced script's `set -euo pipefail` on the caller; no
argument, so the CLI it targets would print usage; and its `CONTAINER_NAME` is
hardcoded to `home-assistant`, so a dead `mosquitto` would have restarted Home
Assistant.

**Nothing is lost.** Every container runs `restart_policy: unless-stopped`,
which covers crashes, non-zero exits and reboots on its own — cloudflared has a
RestartCount of 28 from exactly that. The only uncovered case is a container a
human deliberately stopped, which `unless-stopped` declines to restart by
design. The function is renamed `notify_and_recheck`, which is what it does.

🐛 **Removing the dead line exposed that the check's non-zero exit had always
been an ACCIDENT.** `source` failed on every run, and that failure was the last
command's status, which became the script's. Delete the broken line and the
check would detect a dead container, post its own Slack message, and still
exit 0 — so `enhanced_monitoring_wrapper` would record success, with no state
tracking, no repeat suppression and no ALERT. The function now reports the
container's real state in its exit status.

📌 **The lesson worth keeping: a fix that makes an error message disappear can
remove the only signal that anything was wrong.** Verified by forcing it, not by
reading the diff — mosquitto stopped gives exit 1 and a real
`Sending alert (new or changed failure)` through the wrapper; restarted gives
exit 0.

---

## 2026-08-28 — the regression suite nobody ran

**Decided:** `tests/run_unit_tests.sh` exists and runs every `tests/unit/*_test.sh`,
**because** nothing ran them at all. `run_tests.sh` stages the repo onto a
disposable LXC and connects as root; the unit tests need no container, no network
and no privilege, so they were simply never invoked by anything.

Four of the eleven had been red since `6cfa1f0`, which added **five** variables
to `fleet_health_check.sh.j2` — `agent_opnsense_api_ip`, `_pubkey_pin`,
`_timeout`, `_creds_path` and `agent_opnsense_monitoring_check_name` — without
updating the tests that render it. Eleven days red, and the only reason anyone
noticed was running the suite by hand before adding to it.

📌 **Diff the template's variables against the test's, do not fix them one at a
time.** The first patch supplied `agent_opnsense_api_ip`, and the tests failed
again on the next missing name. Extracting every `{{ … }}` from the template and
subtracting what each test supplies found all five in one pass.

⚠️ **The runner's own failure paths are tested**, because a green runner is
exactly what was missing: a deliberately broken suite makes it exit 1, and a
filter matching nothing exits 1 rather than reporting success — otherwise a
renamed directory would read as "all passed".

**Not merged into `run_tests.sh`**, whose contract (root onto a disposable
container, forcing real faults) is deliberately narrow and stated at the top of
that file.

**Result: 11/11 for the first time in eleven days.** The four recovered suites
cover the agent sweep's snapshot dedup, SSH back-off directives, absence
thresholds and the curl→wget fallback — all read, not merely observed green.

---

## 2026-08-28 — a lamp being switched off is not a fault, and muting it was the wrong price

**Decided:** the HA entity check takes **per-pattern grace windows**, first match
wins, **because** one global 15-minute window cannot serve both a door sensor
that should never be silent and a floor lamp switched off every night. Before
this, such a device could only be allowlisted — which silences its real failures
too. `light.book_floor_lamp` was muted exactly that way earlier the same day,
after paging for 25 hours over ordinary use.

**Why a long window rather than an allowlist entry:** a device that is
legitimately absent part of the day can otherwise only be muted, which discards
its real failures too. A long window keeps both properties — quiet through
normal use, loud on real death.

⚠️ **Corrected the same day: the floor lamp never needed one.** It read
`unavailable` only because its wall switch had been used, cutting power to the
bulb; that switch is meant to stay on. With power restored it reports `on` like
its three siblings, so `unavailable` means broken and the ordinary 15-minute
window is correct. **The fix was the switch, not a threshold** — and a proposal
to stop watching the `light` domain altogether was withdrawn, because six of the
seven lights were already monitored correctly and excluding them would have
deleted working coverage to solve a one-device wiring problem.

The override mechanism stays (it is the right shape for a device that really is
periodically absent) but **the list is currently empty** — nothing needs one.
The television is allowlisted instead, honestly: a TV in standby drops its
network, so `unavailable` is its resting state every night and cannot be told
from a dead TV. Enabling the set's "network standby" option would make it report
`off` and monitorable, like the lights.

📌 **`off` vs `unavailable` is the discriminator worth remembering.** A Shelly
Duo on a *switched* circuit loses power and reports `unavailable`; its three
siblings read `off` because their circuits stay live. `off` means HA is talking
to the device; `unavailable` means it is gone. Three identical bulbs being fine
is what distinguished a real fault from a nightly pattern.

⚠️ **A long window that never fires is an allowlist entry with extra steps**, so
both halves are pinned by unit test: a 12 h switch-off stays silent while a door
sensor beside it still pages, and a week of absence pages anyway. A malformed
override is announced rather than silently falling back to the global default,
which would quietly tighten a window someone widened on purpose.

---

## 2026-08-25 — a controller with every device offline used to read as green

**Decided:** dockassist runs `check_ha_entities.sh` every 10 minutes, asking HA
what entities exist and judging all of them, **because** every check the fleet
had watched the *machinery* — host up, container running, service active, cron
fresh — and all of it was green for the five days the Eve door sensors were
gone. A `matter-server` with zero live subscriptions is byte-for-byte as chatty
as a healthy one.

**Why a grace window rather than instant alerting:** an HA restart flips every
entity through `unavailable` at once. A check that pages on every deploy gets
muted, and a muted check reproduces the exact silence this exists to break. 900 s
was chosen against restarts, not against the fault — the sensors were gone for
five days, so fifteen minutes of patience costs nothing. **Verified by restarting
Home Assistant with the cron live: exit 0 throughout, zero alerts, and the four
transient artefacts cleared themselves.**

**Why stateless domains are excused by DOMAIN, not by an allowlist:** the first
real run found **90 of 296 entities** in `unavailable`/`unknown` and none were
faults. 27 were buttons, which have no state until pressed. An allowlist of 27
button ids stops covering the 28th, and every new Shelly ships one — that is the
hardcoded-list failure the check exists to avoid, reintroduced through the back
door. `unavailable` on the same entity still pages, because that means the
device is gone; proven in both directions by unit test.

**Why the phone's Companion sensors are muted, stated as a cost rather than a
win:** ~20 of them go `unavailable` on any full-tunnel VPN, an already-accepted
edge case. The consequence is that this check can no longer tell a broken
Companion integration from Ignacio being on the VPN. Presence itself stays
covered by `check_presence_health.sh` (renamed from `check_tado_health.sh`
2026-08-26), which watches the trackers by name.

**Refused: seeding the allowlist from whatever was broken on deploy day.** An
auto-baseline would have silently accepted all 90, including anything genuinely
dead, and shipped a check that could never fire. The list is explicit and
versioned; the eleven stale automations in it are holding entries, and item 12
should delete them rather than mute them.

🐛 **A third category the design had not met:** a Shelly Plus Smoke mute button
read `unavailable` — *conditionally available*, since that button exists only
while the alarm sounds. Allowlisted by that one exact name; the detector's real
health rides on `binary_sensor…smoke` and `sensor…battery`, neither allowlisted.

🐛 **The allowlist was seeded from ONE sample, and that was not enough.** The
`--report` run happened while the TV was on. It went off at 23:40 the same night
and the check failed **54 consecutive runs** before anyone looked — a device a
human switches off is `unavailable` for exactly the reason it should be, every
night. Fixed by allowlisting `media_player.cobi_tv*` / `remote.cobi_tv*`, but
the transferable rule is: **a point-in-time baseline only sees what is asleep
right now.** Before trusting a fresh baseline of "normal", ask which devices are
off at this hour and would therefore not appear in it.

📌 **Acceptance was a forced failure, not a quiet check.** `matter-server`
stopped: ten entities dropped, detected in 45 s, alert on `#home-alerts` at exit
code 10 naming both door sensors; restarted: recovery notification, all clear.
That run also exposed [`TODO.md`](../TODO.md) item **20** — `check_container.sh`
has never been able to `source stop_run_ha`, because `~/.scripts` is on no PATH
at all (cron's *or* an interactive shell's). ⚠️ **The first version of this
entry called that "container auto-recovery is a no-op across the host", which
was wrong and is corrected here:** every container runs `restart_policy:
unless-stopped`, which covers crashes and reboots on its own — cloudflared has
restarted 28 times that way. The dead `source` only leaves uncovered a container
a human explicitly stopped, which `unless-stopped` declines to restart by
design. Lesson worth keeping: **a broken remediation is not automatically an
outage risk — check what else already covers the failure before ranking it.**

---

## 2026-08-23 — the door sensors were fine; their only road had moved

**Decided:** dockassist carries a second, **IPv6-only** `wlan0` leg onto VLAN 20
(`thread_wifi_link`, homeassistant role) **because** the Thread border router
now lives there and a Router Advertisement is the only way that route can
arrive — RAs are link-local, and no firewall rule substitutes for one.

Both Eve door sensors read `unavailable` from 2026-08-17 09:37 UTC to 08-22.
Nothing was wrong with them: they never left the Thread mesh and were still
advertising `_matter._tcp` throughout. At 09:33:44 UTC the HomePod acting as
border router moved from the IoT SSID (VLAN 100) to the no-VPN SSID
(VLAN 20) to fix AirPlay. dockassist is on VLAN 100, so its route to the mesh
prefix `fd24:839a:223a::/64` aged out. The first sensor went unavailable 3m36s
later. `ping6` from dockassist returned `Network is unreachable` — no route, not
a timeout.

**Why firewall rules were refused as the fix:** they permit packets a router
would otherwise forward, and none of the three prerequisites existed. dockassist
had no global IPv6 address, no route to the prefix, and **OPNsense carries no
IPv6 at all** — three IPv6 routes, every one of them loopback. There was no
IPv6 transit anywhere on this network to open up. Building it would have meant
ULA addressing on two interfaces, a static route via a *roaming Wi-Fi device's
link-local*, and RAs on VLAN 20 that would have re-disturbed the HomePod — the
device the move was made to protect.

**Why not move the HomePod back:** the move was deliberate and is staying.

⚠️ `ipv4.method=disabled` on that profile is **load-bearing, not tidiness**.
Docker sets `net.ipv4.ip_forward=1` on this host; the only thing stopping
dockassist from bridging the IoT VLAN to VLAN 20 is that `wlan0` holds no IPv4
address. IPv6 forwarding is 0 on every interface.

**The fix rested on a typo, so it now has a guard.** dockassist's Wi-Fi radio
survived only because `config.txt` carried `dt_overlay="disable-wifi"` — the
directive is `dtoverlay=`, unquoted, so it was inert. The role refuses to deploy
if it finds a *valid* disable-wifi overlay, and asserts the route actually
arrived rather than treating an associated radio as success.

---

**Also decided:** the Bluetooth overlay task writes to the config.txt the
firmware actually reads, resolved from where the boot partition is mounted,
**because** it had been writing to `/boot/config.txt` — a 112-byte placeholder
on Bookworm whose first line is `DO NOT EDIT THIS FILE`. `lineinfile` appended
happily and nothing ever read it. dockassist, hifipi and vinylstreamer each
carried `dtoverlay=disable-bt` in the placeholder while the radio stayed
enabled; Bluetooth was off on those hosts **only because the service task beside
it genuinely worked**. Two separate mechanisms, one of which had never done
anything, and the working one masked it.

Standing rules from this went to
[`ARCHITECTURE_DECISIONS.md`](../ARCHITECTURE_DECISIONS.md) — boot-config path,
why `backup: true` cannot be used on vfat, and that a wired host may still need
its Wi-Fi radio.

🐛 **The cleanup regexp was `[[:space:]]` on the first attempt.** `lineinfile`
uses Python regex, where that parses as a character class plus a *literal* `]`,
so it required a `]` at end of line and matched nothing — `found: 0`, reported
`ok`. Caught in `--check` before it reached a host. The same failure mode as the
bug being fixed: config that looks right and does nothing.

**Verified before touching four boot partitions:** all four Pis have `[all]` as
the last section, so an EOF append lands there; `disable-bt.dtbo` exists on each
and the on-device overlay README documents `disable-bt-pi5` as "See disable-bt",
covering cobra's Pi 5; no `config.txt` declares uart or gpio and every
serial-getty is disabled, so restoring UART0 on GPIO 14/15 is inert. Applied
host by host — +21 bytes and exactly one overlay line each, dated backups in
place, `changed=0` on the second run. **Not rebooted:** the overlay lands on each
host's next natural reboot, and Bluetooth was already off at the service layer.

**`disable_bluetooth` is now true for the homeassistant group.** Nothing there
uses BLE: HA's adapter discovery is dismissed (`source: "ignore"`),
`bluetooth.service` is disabled and inactive, `hci0` is DOWN, and
`matter-server` runs without `--bluetooth-adapter`. Companion-app commissioning
uses the phone's radio and is unaffected.

**Left open:** nothing alerted for five days — see [`TODO.md`](../TODO.md) item
15. The mesh still has a single border router — item 16.

---

## 2026-08-19 — exclude the benign line, never the pattern (cwwk's VFIO false positive)

**Decided:** `check_kernel_errors.sh` filters known-benign lines out of the
matches **after** the pattern matches, rather than narrowing the pattern,
**because** the obvious fix — dropping `VFIO` from `WARNING_PATTERNS` — also
makes the check permanently incapable of reporting a passthrough fault. Both
fixes make the alert stop. Only one of them still has a check afterwards.

The benign form, anchored at end-of-line:
`vfio-pci [0-9a-fA-F:.]+: reset(ting| done)[[:space:]]*$`. The anchor is the
whole safety margin — a reset that *fails* carries extra text (`Failed to reset
device`, `resetting failed`, `reset done, device unusable`) and still alerts.

**Why it paged at all:** every OPNsense VM start/stop resets its two passthrough
NICs. The check dedups by md5 of the matched line, but `dmesg -T` renders a
fresh wall-clock timestamp on each, so every restart produced 24 never-before-
seen signatures. The dedup was working exactly as written and could never have
caught these.

**Proven by forcing the failure on cwwk**, against real `dmesg` and a copy of
the real state file, through the *deployed* script as the cron user:

| injected line | exit |
|---|---|
| *(none — the 24 reset lines that paged that evening)* | `0` OK |
| `vfio-pci 0000:03:00.0: Failed to reset device` | `1` WARNING |
| `vfio-pci 0000:01:00.0: resetting failed` | `1` WARNING |
| `vfio-pci 0000:03:00.0: DMAR: DMA fault addr 0xdeadbeef` | `1` WARNING |
| `vfio-pci 0000:01:00.0: reset done` *(benign)* | `0` OK |

A laptop unit test pins the same thing without a host or a container —
`tests/unit/kernel_vfio_benign_test.sh`, 8 assertions. It was confirmed to
**fail against the pre-fix script** before being trusted; a green test that was
never seen red proves nothing.

🔴 **The fixture lied and the host told the truth.** The hand-built laptop
fixture held only reset lines, so it went green while cwwk still exited `1`:
real `dmesg` also carries `VFIO - User Level meta-driver version: 0.3` and
`vfio-pci <BDF>: enabling device (0002 -> 0003)`. **Left unexcluded on
purpose** — reasoning that they are logged once per module load, so their
timestamps are stable, their md5s dedup correctly, and they were already in
cwwk's state file; they would cost one alert per *host* reboot, not per VM
restart, which is the thing that was actually wrong.

⚠️ **That reasoning was wrong and this was reopened on 2026-08-31** — see the
entry at the top of this file. `dmesg -T` timestamps are rendered at read time
from a buffer a reboot empties, so the boot lines do **not** dedup across
reboots, and the 2026-08-30 reboot paged. Both are now excluded.

---

## 2026-08-19 — hifipi's amixer alerts: the fix sat in git for four months

**Closed** (fix hand-applied 2026-08-02, verified 2026-08-19: zero `Script
Failed on hifipi` in `#home-alerts` across two Sunday cycles). The March commit
fixing the alert was never deployed, **because** the audio scripts are deployed
only by the `audio_playback` role — `deploy_monitoring.yml` syncs
`scripts/common/` alone, while its name (and `CLAUDE.md`) promise more. That
drift class is now TODO item 10's checksum blank; the wording fix is item 12.

**It was three bugs, not one**, and redeploying the old fix alone would not have
silenced it: the control names (`Master`/`Digital` never existed on this DAC),
an unprivileged `alsactl store` under `set -e`, and a volume parse whose guard
could never pass — `grep 'Left:|Mono:'` matches the empty `Mono:` header too, so
`VOLUME` was multi-line and the threshold **never evaluated**. A DAC at 10%
would have been reported "configured correctly".

📌 **On any `Script Failed` alert, diff the deployed script against the repo
before diagnosing its logic.** A Tier 2 investigation correctly root-caused this
and still recommended writing a patch that had existed for four months.

---

## 2026-08-18 — the job that stops a service announces it (cobra's 04:00 alert)

**Decided:** the job doing the stopping declares a **maintenance window** —
`~/.maintenance/<unit>`, holding an expiry epoch and a reason — and
`system_health_check.sh` downgrades that one unit from ❌ to ⚠️ while the window
is open, **because** the alternative on the table was making the check tolerate
a flap, which weakens it for every service on all seven hosts to fix one known
22-second stop on one.

**The distinction that makes it safe:** a retry *guesses* that a down service is
coming back, so it must stay small enough not to hide an outage. A window is a
*statement* by the job that stopped it, so it can be believed outright — but only
for the unit it names, and only until it expires.

**Decided:** an **expired** window is a louder error than no window at all
(`EXPIRED maintenance window, the job that stopped it never restarted it`),
**because** the failure it exposes — a backup killed between `stop` and `start`,
leaving the service down indefinitely — is worse than the false positive the
window exists to remove. Same reason a corrupt or truncated marker reads as *no
window*: this fails closed.

🔴 **Suppression is not silence.** A suppressed service still prints a line
naming the job that opened the window; what it stops costing is the exit status.

**Also decided:** `check_plex.sh` honours the same window. It runs `0 * * * *`
and the backup runs `0 4 */7 * *` — the same minute, with no ordering between
them — so its self-heal could `systemctl restart` Plex *while the backup was
copying `Preferences.xml`*, putting a torn config in the archive and hiding it
behind the backup's own `start`. Unfired, but only by luck of scheduling.

**Proven by forcing all three states on cobra**, not by reasoning about them:
during a real `backup_plex_config` run the check printed ⚠️ and exited **0**;
with Plex genuinely stopped and no marker it printed ❌ `(4 checks over 36s)` and
exited **1**; with an expired marker it printed the EXPIRED error and exited
**1**. 15 laptop assertions (6 of which fail against `main`) and a container case
green on CT 199 under `dash`.

✅ **Production-confirmed 2026-08-22**, the next `*/7` run: window announced under
cron at 04:00:02 (which is what proves `$HOME` resolves there — the one thing a
forced run cannot show), Plex back at 04:00:23, backup exit 0, marker cleaned up,
`#home-alerts` silent. ⚠️ **But the suppression did not fire that morning**: the
`2-59/15` check sampled at 04:02, after Plex was back, and `check_plex.sh` read
`active` at 04:00:02 by a fraction of a second. The offset carried it; the window
was insurance. It stays proven only by the forced runs — which is the point, since
the offset stops covering a stop that takes longer than two minutes.

🐛 **`scripts/services/media/backup_plex.sh` was deleted**: a byte-identical,
**unreferenced** copy of the file the role actually deploys
(`roles/services/plex/files/backup_plex_config`) — and every comment in the repo
cited the copy that does not run. Editing it would have changed nothing on cobra.

📌 **The mitigations from 2026-08-15 (D6) are kept, not replaced**: the 36 s
re-check and the `2-59/15` cron offset still cover *unannounced* restarts, which
is hifipi's weekly audio-stack case. This adds the announced kind.

---

## 2026-08-18 — the test rig is green, and no longer root-blind

**Decided:** cases **ARRANGE as root and EXERCISE as `$INFRA_USER`** (the
`run_uut_as` split), **because** the two halves answer different questions and
neither survives being collapsed into the other. Arranging a fault means
stopping cron, filling disks, moving root-owned logs and chowning directories —
running the suite unprivileged end to end was tried and gives **8 of 10
`PRECONDITION FAILED`**, proving nothing about anything. But the fleet's checks
run as the infrastructure user under cron, so a root-only exercise cannot see a
permission fault at all.

**Refused, do not reopen:** G1's prescription that "the runner connects as the
infrastructure user and cases escalate with `sudo`". It is backwards, it was
measured to be backwards, and the runner stays connecting as root.
↳ **Superseded 2026-10-03** by the owner: the measurement was of a run with *no*
privilege; arranging through sudo was never measured, and root SSH had stopped
reaching any bootstrapped container. See ARCHITECTURE_DECISIONS.md "Test
Environments".

**The split is demonstrated, not asserted.** `chmod 0600
/etc/apt/apt.conf.d/20auto-upgrades` is a fault only an unprivileged reader
sees. Same case file, same fault: `--case health_baseline` FAILS as `choco` and
PASSES with `INFRA_USER=root`. The A/B is in `tests/README.md` as the way to
re-verify — **if both legs ever agree, the exercise step stopped dropping
privilege and the suite is blind again.**

**Decided:** `health_no_internet` exercises **both** branches of `check_network`
— `/etc/hosts` for the name (→ *resolver problem*) plus a **`/32` blackhole
route** for the probe IP (→ *genuine outage*) — **because** the case had gone
stale: it blocked only the name and asserted `Internet: unreachable`, while the
script had been rewritten to probe a name *and* an IP literal precisely to tell
those two faults apart. **The check was right and the test was wrong**, which is
the dangerous direction: the reflex is to "fix" the script until the old
assertion passes, undoing a real improvement. A `/32` blackhole is used rather
than dropping the default route because the latter severs the SSH session, so
`cleanup` never runs and the container is left unreachable.

**Decided:** the case **parses `NETWORK_PROBE_IP`/`_NAME` out of the script**
and asserts what the parse *yielded*, **because** a case that hardcodes
`1.1.1.1` keeps testing `1.1.1.1` long after the script has moved on, and
reports green while covering nothing.

**Decided:** the runner refreshes the rig's upgrade timestamp during staging by
running `unattended-upgrade --dry-run` for real (0.7 s), **because** CT 199 is
`onboot 0` and sits stopped between sessions — at 7 days `check_auto_upgrades`
fails and hands a non-zero exit to every case on the box. Chosen over appending
a line to the log so the entry comes through the same code path the fleet uses.

**Decided:** `health_disk_full`'s cleanup waits (bounded 30 s) for the space to
come back, **because** rpool frees asynchronously and the *next* case was still
reading `Disk /: 89%` and satisfying `assert_exit_nonzero` on that leftover.

📌 **Asserting on exit status alone lets a case pass for the wrong reason.** It
happened twice in this work — once on a stale-upgrade failure, once on leftover
ballast — and both times only a wording assertion caught it. Every case now
asserts on wording as well as status.

**Still open:** `wrapper_state_collision` has never dropped privilege — see
[`TODO.md`](../TODO.md) item 46.

## 2026-08-17 — opnsense is read over its API, not a shell (L-H)

**Decided:** the fleet sweep checks the firewall over HTTPS with a scoped,
API-only credential — no SSH key, no shell — **because** OPNsense rewrites every
non-admin account's shell to `nologin` whenever it regenerates users from
`config.xml` (`auth.inc:351`). A shell there is on loan and was reclaimed twice.
Nothing in the sweep SSH-authenticates at the gateway any more, which retires the
CrowdSec self-ban that turned monitoring into the 2026-08-03 outage.

**Refused, do not reopen:** `pw usermod` (bypasses an intentional control and
self-reverts) and dropping opnsense from the sweep (its own crons only report
while it is well).

**Decided:** pin the firewall's **public key**, not its certificate, **because**
OPNsense does not auto-renew its self-signed cert (core#4567, #7385), so
`--cacert` guaranteed a page on an expiry date — an alert about a calendar.
Certificate lifecycle is the software's problem; **a cert-expiry pre-warning was
proposed and declined.**

**Decided:** monitoring freshness comes from healthchecks.io via a **new
unconditional heartbeat**, **because** FreeBSD's cron logs no job executions
(unlike Debian's, which syslogs every `CMD`), and **because** the two pre-existing
opnsense heartbeats ping only when the thing they check is healthy — reusing them
would report the firewall's monitoring dead every time the WAN blipped.

Standing rules produced → `ARCHITECTURE_DECISIONS.md` § *opnsense is read over the
API*. Operator reference → `docs/OPNSENSE_API.md`.

---

## 2026-08-16 — cwwk KSM codified, and the power tuner stopped lying (L-E)

**Decided:** `ksmtuned` is **masked** via `proxmox_disable_ksm`, not merely
disabled, **because** the unit ships `UnitFilePreset=enabled` — `disabled` is
precisely the state a rebuild undoes. KSM costs ~3 °C here and pays nothing back
on this guest topology (one large VM plus LXCs already sharing the host kernel).

**Decided:** `cwwk_power_tuning.sh` reads every write back and exits non-zero on
mismatch, logging `before -> after` rather than a final value, **because** both
writes were `|| true` behind silent `[ -w ]` guards — the unit reported success
whether or not it applied anything, and logged nothing on any boot. A correct
final reading does not prove the script caused it.

📌 **A oneshot that exits 0 and prints nothing is indistinguishable from one that
did nothing.**

---

## 2026-08-16 — vinylstreamer's plug automates a manual power-cycle (L-I W2)

**Decided:** Home Assistant power-cycles the Shelly at `10.30.100.217` when
vinylstreamer goes offline, **because** Ignacio had been doing it by hand (twice
in the preceding week) and the host had **no external detection of any kind**.
Both device hazards were verified closed first (`initial_state: on`,
`autorecover_voltage_errors: true`) so the plug cannot latch off and strand it.

**Decided:** every branch pages `#home-alerts` **even when it refuses to act**,
**because** the plug is remediation, not a fix — silence would let a worsening
fault hide behind successful cycles.

⚠️ **W2's forced acceptance tests contaminate the 7-day cycle counter** — exclude
2026-08-16 when judging whether the fault is recurring.

---

## 2026-08-16 — independent monitoring tails, one diagnosed wrong (L-D)

**Decided:** logrotate configs carry `su`, deployed to 7 hosts, **because**
without it rotation fails silently on directories the rotating user does not own.

**Decided:** cobra's `nmbd` is masked, **because** it lost a boot race and its
ordering is already correct — an intermittent race that will recur, not a
misconfiguration.

📌 **Two traps this produced, both reusable:** `--tags <role>` is **not** a scoped
change when the role has never converged on that host — it is a full first-time
apply. And **a code fix does not repair the state the bug already wrote.**

---

## 2026-08-14 — the alert flood is dead, and a dead host reads differently (L-F)

**Decided:** the wrapper suppresses repeat alerts on a doubling interval (1h base
→ 24h cap) rather than re-alerting hourly, **because** ~92% of `#home-logging`
traffic was one fault repeating.

🔴 **The point was never quieter alerts — a lobotomised check is also quiet.**

**Decided:** a host that authenticates but cannot run anything gets its own
branch (`UP but no usable shell`), **because** it previously collapsed into
`UNREACHABLE`, which is what a powered-off box looks like. The detection worked;
the wording hid what it found.

⚠️ **Not covered, and still not:** a *flapping* fault. Deferred as "fix forward if
annoying".

---

## 2026-08-13 — agent-lxc Tier 2 live, and the sweep had never run (L-C)

**Decided:** Tier 2 investigation runs on OpenCode + Sonnet, gated on a snapshot
being newer than the last investigated, **because** an unguarded trigger
re-investigated and re-billed a persistent fault every hour.

🔴 **The container executed zero jobs for its first 12 days** — every cron died on
a redirect into a directory that did not exist, before the script was reached.
Silent because agent-lxc was the only host without a healthchecks.io check.

📌 **"Merged" is not a state this fleet has; `changed=0` on a second run is.**
CT 103 ran a 3-week-old build of already-merged code for ten days, including the
fix for an outage it had itself caused.

---

## 2026-08-13 — the monitoring sprint, live on all 8 hosts (L-B)

**Decided:** `critical_services` is declared per host, **because** every host fell
back to the built-in `ssh cron fail2ban` — so what each host *exists to do* was
covered only by the generic `systemctl --failed` sweep, which sees a crashed unit
and is blind to one stopped cleanly. Proven by a real fault: cobra's `nmbd` had
been dead four days and nothing had said so.

🐛 **A bug this surfaced that would have shipped silently:**
`origin=Ubiquiti Networks, Inc.` **cannot work** — unattended-upgrades splits
patterns on commas into `key=value` pairs, so an Origin containing one *raises*
rather than failing to match. Use `site=`.

🐛 **`'CHANGED' in 'UNCHANGED'` is `True`.** A substring test restarted Home
Assistant on every `services.yml` run since 2026-07-12; `no_log: true` hid the
stdout that would have shown it. Compare whole values, not substrings.

🔴 **The §1a FreeBSD fixes are dormant code running on no production host** —
`deploy_monitoring.yml` excludes `system_health_check.sh` from FreeBSD. Do not
carry them forward as verified.

---

## 2026-08-13 — `system_health_check.sh` could never fail, and now can

Every check printed its ❌ and the script exited 0 — on every host, every 15
minutes, since forever, because nothing aggregated the counts and a script's
status is that of its last `echo`. **Decided:** per-check counted returns summed
into a real `exit`, **because** the wrapper keys purely on exit status — a check
that reports only by printing contributes nothing (a rule that already had to be
re-applied to `check_link_speed`).

**Six false-failure classes were fixed before arming it**, each one a page-every-
15-minutes the moment aggregation landed: the FreeBSD load parse returned the
clock (`12:27AM` → "200%"); containers divided the *host's* load by their own
core count (replaced with cgroup CPU pressure, calibrated at 80% `avg300`); ZFS
ARC counted as used memory (cwwk read 82% for a true 52%); the upgrade log was
unreadable to a user bootstrap never put in `adm`; service names were hardcoded
per OS (now inventory-driven with an rc-script probe); and a pending-reboot check
was added so `auto_reboot: false` on cwwk trades an unannounced reboot for a
7-day-graded to-do, not an unnoticed unpatched kernel.

📌 **"The error stopped" is satisfied by both a fix and a lobotomy.** Every one
of these was closed by forcing the failure and watching it fire, in both
directions — a test that does not fail against `main` proves nothing.

---

## 2026-08-13 — three cron jobs, one state file (the #home-logging flood)

dockassist's three `check_container.sh` jobs shared one wrapper state file —
the state name derives from the script *basename* — so three same-second writers
trampled it, the daily-heartbeat dedup never persisted, and 92% of
`#home-logging` was three duplicated messages. **Decided:** distinct
`--monitoring-name` per job, documented as **required** whenever two jobs on a
host wrap the same script, **because** the flag read as cosmetic — an API
footgun, not operator error (adoption was 0–5 jobs per host).

Wrapper hardened in the same change: `mktemp` for the state temp file (disarms
the race fleet-wide), unrecognised `--heartbeat-interval` values are **fatal**
instead of silently disabling heartbeats, and `never` is first-class. An absent
flag still defaults to `daily` — silence is the one signal monitoring must never
default to.

---

## Smaller closed items

- **2026-11-12 — OPNsense's VM cut from 12 GiB to 8200 MiB (PER-178).**
  This reopens the 2026-08-19 "don't trim" entry below on its own trigger: the
  UniFi OS Server VM made cwwk short (5.8 GiB available, the 4 GiB spike VM
  would leave ~2 GiB, and OPNsense's QEMU was the largest OOM target). OPNsense's
  own RRD history, read over the scoped API, put active plus wired at about
  3.3 GiB at most (daily averages over 13 months), with free never below 59 %.
  With PCI passthrough the allocation is pinned whole, so only a smaller
  `memory` frees anything. Ignacio set it in the Proxmox UI and applied it
  with a Proxmox reboot (an in-guest reboot does not apply a pending change),
  at home. Checked afterwards: cwwk available went from 5.8 to 9.5 GiB; the
  firewall reports 8149 MiB total and 1.4 GiB used with swap untouched; the
  default route, DNS and the Mullvad exit are all up.
- **2026-10-12 — the wrapper no longer writes every Slack payload to `/tmp` (item 49, PER-116).**
  It wrote `/tmp/slack_payload_debug.json` before every send. On the workbench, where root and
  `autobuilder` both run it, the second account was refused, and the file was script output
  every account could read. Now only a payload Slack *rejected* is kept, at
  `<state file>.failed_payload.json`, created 0600 by the account that ran the job.
  `tests/unit/wrapper_payload_file_test.sh`: the old wrapper fails all three checks.
  `deploy_monitoring.yml` ships it fleet-wide and deletes the old `/tmp` file.
- **2026-10-12 — `ha_state`'s last error branch forced, without touching the live secrets (item 19, PER-16).**
  The deployed helper, with only its `SECRETS=` line rewritten to a throwaway copy that lacked
  the key, printed `ha_state: key ha_monitor_token is absent from …` and exited 1, run as
  `read_agent` on dockassist. A `cmp` confirmed that line was the only difference from the
  deployed file. A path override was deliberately not added: the helper runs through `sudo`, so
  an override would let the caller choose a file for root to read. All three branches have now
  run on the host.
- **2026-10-12 — the FreeBSD branches of `system_health_check.sh` are deleted (item 6, PER-20).**
  `deploy_monitoring.yml` removes the script from opnsense, which runs its own
  `check_system_health.sh`, so the service, load, memory, ping and link-speed branches for FreeBSD
  ran on no host. That included a `ping -W` in milliseconds that no reply could beat. No stock
  FreeBSD test VM was being built, so they are deleted (git has them), along with the test cases
  that exercised them. Proof the Linux path is untouched: the old and new scripts, run back to
  back as `read_agent` on cobra, cwwk, unifi, dockassist and vinylstreamer, gave identical
  output (numbers masked) and the same exit codes.

- **2026-08-19 — cwwk memory trim considered and dropped.** OPNsense's VM is
  allocated 12 GB and uses ~3.5 GB, but the host has headroom and shrinking it
  costs a firewall restart (= internet outage). Revisit only if cwwk actually
  runs short; do not re-propose on the numbers alone.
- **2026-08-13 — unifi-lxc `--tags ssh` applied.** It was the one host the SSH
  role had not reached since Oct 2025 — the only sshd_config diff and root-shell
  outlier in the fleet.
- **2026-08-10 — cabinet fan fitted** (Noctua NF-A12x25 G2, mechanical switch
  that survives a power cut — the old fan's soft-latch reset-to-off caused both
  outages). Door position dominates: 94 °C closed vs 81 °C resting on the same
  load. Vent sizing continues as TODO item 8; runaway-process detection the fan
  silenced is item 9.
- **2026-08-06 — Tier 1 backs off a host that rejects auth**, reporting the
  finding without connecting, because retrying hourly is what got the observer
  CrowdSec-banned by its own gateway. Scoped to rejected auth only — a host that
  is merely down keeps being probed.
- **2026-08-01 — Zyxel XGS1250-12 telemetry: none obtainable.** No SNMP
  (confirmed by Zyxel staff), no temperature readout; the overheat downshift
  applies only to 10G *copper* ports and this link is an SFP+ DAC. An external
  probe (TODO item 13) is the only route — do not re-derive.
- **2026-07-13 — bathroom Tado radiator flapping.** Batteries swapped + `for:`
  20 min + a global 6h cooldown, validated against 10 days of recorder history
  (healthy devices' blips are all <5 min; only the degraded head produced
  10–102 min outages). Per-entity timers rejected as overengineered for
  monitoring-only entities.
- **2026-08-16 — dockassist `services.yml` idempotency (D5).** The recorded
  one-character fix was **inert**; the real cause was two writers on one
  container (`docker run` stores binds verbatim, `community.docker` normalises to
  `:rw`). `force_source` dropped from all three pulls.
- **2026-08-06 — opnsense `scripts_dir` made consistent.** Written, deployed
  later; the migration is why opnsense's `.scripts` directory reports `changed`
  where other hosts report `ok`.
- **2026-08-06 — cwwk auto-reboot decided and written.** `Automatic-Reboot
  "False"`, 3 config lines not 4; a fourth means deleted tasks returned.
- **2026-07-26 — SMART disk-health monitoring** deployed.
- **2026-07-20 — `detect_audio.log` logrotate fix.** A held-open fd across daily
  rotation left the log empty for days. Fixed by dropping the file entirely
  (journal-only). General warning for any long-lived process with a custom file
  logger.
- **2026-07-15 — Wyze → Shelly Duo G3 migration.** Entities renamed in the
  registry to the old semantic IDs; `wyzeapi` removed.
- **2026-07-18 — amp power + input switching**, live-verified end to end.
  Architecture: `docs/AUDIO_AUTOMATION.md`.
- **2026-07-12 — MQTT broker on dockassist.** Mosquitto authenticated, HA wired
  via injected config entry. The passwd file must be uid-1883-owned or the broker
  crash-loops.
- **2026-07-01 — Shelly gas false-alert fix.** CoIoT unicast + recovery debounce;
  validated 0 flaps/day against a ~1–3/day baseline.
