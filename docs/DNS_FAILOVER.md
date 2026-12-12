# DNS failover on opnsense

Unbound forwards every public name to the four in-tunnel Mullvad resolvers
(`10.64.0.1`, `.3`, `.7`, `.11`, one per WireGuard tunnel). If all four stop
answering, the house has no DNS, and OPNsense has no setting that falls back.
`scripts/services/opnsense/monitor_dns_failover.sh` is that fallback. It runs
from cron every minute as `choco`.

**Failing open to Cloudflare is a decision, not a gap** (Ignacio, 2026-12-06).
During an all-tunnels outage, DNS keeps working, and the queries become visible
to Cloudflare. Privacy degrades; the house does not go dark.

---

## How it works

| Minute | Mullvad resolvers | Action |
|---|---|---|
| 1–2 | none answer | count |
| 3 | none answer, 1.1.1.1 answers | **enable** the failover forwarder, reconfigure Unbound, alert |
| 3 | none answer, 1.1.1.1 silent too | don't switch (a WAN outage), page **DNS CRITICAL** |
| … | any answers again, 3 minutes in a row | **disable** the failover forwarder, reconfigure Unbound, alert |

**The switch adds, it never replaces.** The script owns exactly one Unbound
forwarder: server `1.1.1.1` with the description `DNS failover - managed by
monitor_dns_failover.sh, keep disabled`. It stays disabled until an outage.
Failover enables it, next to the four Mullvad forwarders. Recovery disables it.
Nothing else in Unbound's configuration is read or written. So a GUI change made
during an outage survives the switch back by construction.
`tests/unit/monitor_dns_failover_test.sh` proves that by changing two forwarders
mid-outage.

The 2025 version replaced the four Mullvad addresses with `sed` on
`/conf/config.xml`, and switched back by copying a backup over it. That would
have lost any GUI change made in between. It also never worked: `config.xml` is
`0640 wwwonly:wheel`, so `choco` could read it but not write it, and the first
`cp` killed the script under `set -eu`. It died silently, every minute, because
cron output on the firewall goes nowhere (there is no `sendmail`) and its
"local alert log" sat in `/var/log`, which `choco` cannot write.
[PER-217](https://linear.app/lacopadeeuropa/issue/PER-217) has the
measurements.

**The switch goes through the OPNsense API**, on loopback:

```
GET  api/unbound/settings/search_forward              find the owned forwarder
POST api/unbound/settings/toggle_forward/<uuid>/<0|1>  explicit, not a flip
POST api/unbound/service/reconfigure                  regenerate and restart Unbound
GET  api/unbound/settings/search_forward              read back: did it stick?
```

Read from the OPNsense 26.7.9_3 source on the box: `toggle_forward` and
`reconfigure` refuse anything but POST. An explicit `0`/`1` sets the field
instead of flipping it. The forwarder template (`Unbound/core/dot.conf`)
renders only enabled entries, and puts every `forward`-type entry with an
empty domain into one `forward-zone "."`.

An API write is an ordinary config change: OPNsense validates it against the
model, and records it in config history with the API user's name.

## How a failure reaches a person

Every failure path pages the alert channel (`#home-alerts`) from the script
itself. Cron output on the firewall reaches nobody. The firewall resolves its
own names through `1.1.1.1` (`/etc/resolv.conf`), not Unbound, so Slack stays
reachable while the tunnels are down.

| Page | When | Closes with |
|---|---|---|
| 🚨 DNS FAILOVER FAILED | the switch was needed and the API refused it (the reason is in the message) | ⚠️ DNS FAILOVER ACTIVE on the next minute that succeeds, or ✅ "answers again" |
| 🚨 DNS CRITICAL | Mullvad and 1.1.1.1 both unreachable | ✅ "answers again" |
| 🚨 could not switch back | Mullvad is back and disabling the forwarder failed | ✅ DNS RECOVERED |
| 🚨 NOT ARMED | the hourly self-test: the API refused a read, or the forwarder is missing or duplicated | ✅ armed again |
| 🚨 monitor crashed | any unexpected exit (EXIT trap; quotes the last log line) | ✅ runs cleanly again |

A page that stays unresolved repeats every 30 minutes; it is never silenced. A
page Slack did not accept is retried the next minute. The local log is
`~/.logs/dns_failover.log`. The self-test also disables the forwarder if it
finds it enabled while Mullvad is healthy, because then it only leaks queries.

## The API user, and the trade-off

| Field | Value |
|---|---|
| Username | `dns_failover_api` |
| Password | scrambled (tick *Generate a scrambled password*) |
| Authorized keys | **empty**: no SSH path |
| Groups | none |
| Effective privileges | **Services: Unbound** (`page-services-unbound`) only |

**Why that privilege.** In the 26.7.9_3 ACL files, the forwarder and
reconfigure endpoints are matched by one pattern only: `api/unbound/*`, held by
`page-services-unbound`. No narrower privilege covers forwarders; the
*Overrides* one covers host and domain overrides, not forwarders. So the key can
change **any Unbound setting**, including stopping it. It can't touch firewall
rules, VPN, users or the system.

**What a leaked key costs:** whoever holds it and can reach the web GUI can
redirect the house's DNS. The key lives in the vault and in
`~choco/.config/opnsense_failover_api.creds` (0600). Anyone who has `choco` gains
nothing from it, because `choco` already has unrestricted sudo. *Not
verified:* whether OPNsense can bind an API key to a source address. It is not
assumed here.

**Why not a narrow sudo rule instead.** `choco` is in `wheel`, which OPNsense itself grants unrestricted sudo (`sudoers.d/20-opnsense`, see [AGENT_ACCESS.md](AGENT_ACCESS.md)),
so a narrow rule restricts nothing unless the blanket rule goes. It would also
keep the script writing `config.xml` with `sed`, which skips OPNsense's
validation and config history, and races GUI saves. Config changes on opnsense
go through its GUI or API, never hand-edited files.

**TLS: `-k` on loopback, unpinned.** Only root on the firewall can sit between
the script and `127.0.0.1:443`, and with root the key is moot. The sweep pins the
key because it crosses the LAN ([OPNSENSE_API.md](OPNSENSE_API.md#tls-the-public-key-is-pinned-the-certificate-is-not));
a pin here would buy nothing and add a re-pin chore.

The secret reaches `curl` as a config file on stdin, never argv. The unit test
checks that.

## Setup, once

1. **Create the user** in the GUI, as in the table above, then *API keys → +*.
   This is the one step with no CLI ([why](OPNSENSE_API.md#creating-the-credential)).
2. **Vault:** `vault_opnsense_failover_api_key`, `vault_opnsense_failover_api_secret`.
3. **Deploy:** `ansible-playbook ansible/playbooks/deploy_monitoring.yml --limit opnsense --check --diff`,
   then without `--check`. It ships the script and the credential file. The
   cron line does not change.
4. **Provision the forwarder:** `ssh opnsense '~/.scripts/monitoring/monitor_dns_failover.sh --provision'`
   prints `created: <uuid> (disabled)`. It is idempotent. A disabled entry
   renders nothing, so Unbound is not touched.
5. **Check:** `--status` prints `ARMED`, and the GUI shows the entry under
   *Services → Unbound DNS → Query Forwarding*, disabled.

Between steps 3 and 4 the self-test pages **NOT ARMED** within a minute. That
is expected and true, and it is the first live proof that a failure reaches
Slack.

---

## The supervised end-to-end test

⚠️ **Only with Ignacio present, at the laptop, wired.** Phase 2 breaks the
house's DNS for up to ~4 minutes by design.

**Before starting:** open the GUI by IP (`https://10.30.40.254`) and an SSH
session to opnsense. Both keep working without DNS. Run `--status` and confirm
`ARMED`.

### Abort, at any moment

| What is wrong | Do |
|---|---|
| The fallback itself misbehaves | `~/.scripts/monitoring/monitor_dns_failover.sh --switch-back` (disables it and reconfigures Unbound at once) |
| Phase 1 should stop | `rm ~/.config/dns_failover_simulate_outage`; recovery follows in ≤ 4 min |
| Phase 2 should stop | GUI → *Firewall → Rules → Floating* → disable the `PER-217 test` rule → *Apply*. Mullvad DNS is back at once |
| Unbound wedged | GUI → *Services → Unbound DNS → General* → *Apply* |
| Laptop lost DNS | `ssh 10.30.40.254`, and the GUI by IP, still work |

The simulate flag stops counting after 60 minutes, so a forgotten one cannot
keep the house on Cloudflare.

### Phase 0: a failed switch reaches Slack (zero DNS impact)

The API refuses the switch because the credential is unreadable, so Unbound
cannot change.

1. `chmod 000 ~/.config/opnsense_failover_api.creds; touch ~/.config/dns_failover_simulate_outage`
2. On the third simulated minute, **expect** `#home-alerts`: *🧪 SIMULATED … 🚨 DNS
   FAILOVER FAILED … enabling the 1.1.1.1 forwarder failed*. `dot.conf` is
   unchanged.
3. `chmod 600 ~/.config/opnsense_failover_api.creds`. Keep the flag: the next
   minute's retry succeeds, and that is step 3 of Phase 1. The *ACTIVE* message
   replaces the failed alert; no separate resolve is sent.

### Phase 1: a real switch, tunnels untouched (a restart blip only)

1. Baseline from the laptop: `dig @10.30.40.254 example.com +short`.
2. `touch ~/.config/dns_failover_simulate_outage`.
3. Within ~3 minutes, **expect**:
   - `#home-alerts`: *🧪 SIMULATED … ⚠️ DNS FAILOVER ACTIVE … Unbound answering: yes*;
   - `--status`: `ACTIVE`;
   - `sudo grep forward-addr /var/unbound/etc/dot.conf` lists `1.1.1.1@53`
     next to the four Mullvad addresses;
   - laptop `dig` still answers.
4. **The GUI-change test:** edit the ES1 forwarder's description (append
   ` PER-217`), in the GUI or through the API's `set_forward/<uuid>`, which is
   what the GUI calls.
5. `rm ~/.config/dns_failover_simulate_outage`. Within ~4 minutes, **expect**
   *✅ DNS RECOVERED*, `--status` `ARMED`, `1.1.1.1` gone from `dot.conf`, **and
   the ES1 description edit still there**. Then revert the description.

### Phase 2: real Mullvad DNS outage (house DNS down ≤ ~4 min)

This is the only phase that proves what the unit test can't: that Unbound
answers through `1.1.1.1` while its four Mullvad forwarders are dead.

1. GUI → *Firewall → Rules → Floating → +*: **block**, *quick*, direction
   **out**, interfaces: the four Mullvad DNS tunnels (`wg0`, `wg3`, `wg7`,
   `wg11`), TCP/UDP, destination `10.64.0.0/16` port 53, description
   `PER-217 test - delete after`. *Apply*. The tunnels keep carrying all other
   traffic.
2. On the box, at once: `drill @10.64.0.1 mullvad.net`. **It must fail.** If it
   still answers, the rule does not catch the firewall's own traffic (*not
   verified* that a floating `out` rule does). Disable the rule and stop:
   Phase 2 needs another method, decided then.
3. Within ~3 minutes, **expect** *⚠️ DNS FAILOVER ACTIVE … Unbound answering:
   yes* (not SIMULATED). From the laptop, `dig @10.30.40.254` answers for a few
   names never asked before. Note how long the first answers take: Unbound has
   to learn that the four Mullvad forwarders are dead.
4. Disable the rule, *Apply*. Within ~4 minutes, **expect** *✅ DNS RECOVERED*.
5. Delete the rule. `--status` → `ARMED`.

**Pass:** every *expect* above was seen. Record the Slack messages and the
answer latencies on PER-217.

---

## What was verified, and what was not

**Supervised test, 2026-12-11 (Phases 0 and 1 passed):**

| Time (CET) | What happened |
|---|---|
| 23:35:45 | Credential set to 000; simulate flag on |
| 23:38:00 | Third failing minute: the switch failed on the credential. *🧪 SIMULATED 🚨 DNS FAILOVER FAILED* reached `#home-alerts` (HTTP 200). Unbound untouched |
| 23:38:20 | Credential restored to 600 |
| 23:39:02 | The 1.1.1.1 forwarder was enabled. `dot.conf` listed `1.1.1.1@53` next to the four Mullvad addresses, Unbound answered (82 ms), the laptop resolved, *⚠️ DNS FAILOVER ACTIVE* was sent, and `--status` showed `ACTIVE` |
| ~23:39:30 | ES1 description changed through `set_forward` (HTTP 200) |
| 23:39:54 | Flag removed |
| 23:42:02 | Third healthy minute: switched back. *✅ DNS RECOVERED* was sent, `dot.conf` was back to Mullvad only, `--status` showed `ARMED`, and no alerts were open. **The ES1 edit made during the outage survived**, as did two LaLiga forwarders added after provisioning |

The reply shapes of `search_forward`, `toggle_forward`, `set_forward` and
`reconfigure` on 26.7.9_3 are now verified by this run.

Phase 2 (real Mullvad DNS outage) has not been run. It is the only check that
Unbound answers through `1.1.1.1` while the four Mullvad forwarders are
actually dead, and that Slack is reachable with the tunnels down.

**Setup, 2026-12-06:**

- **Measured on the box, read-only:** the permissions above. `configctl` works
  for `choco` on any action without `allowed_groups` (`configd.socket` is 0666;
  `service/modules/actions/base.py:67`), so it was never the blocker. No
  `sendmail`. The firewall's own `resolv.conf` is `1.1.1.1`. The loopback API
  answers an unauthenticated call with 302. The forwarder layout, endpoints and
  ACL patterns were read from the running version's source.
- **Unit-tested against stubs:** every row of the tables above. Mutants that
  drop the page, clobber a GUI change, drop the crash trap, put the secret on
  argv, or honour a stale simulate flag are each caught.
- **Settled by the 2026-12-11 test:** the API reply shapes. **Still open
  (Phase 2):** Unbound's behaviour with four dead forwarders and one live one,
  and whether Slack is reached over the WAN while the tunnels are down.
