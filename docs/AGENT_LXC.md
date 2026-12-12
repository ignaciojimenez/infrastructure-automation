# Agent LXC — Fleet Observer & Investigator

An always-on, read-only container (`agent-lxc`, CT 103, `10.30.40.203`) that watches the
whole fleet, and — when something breaks — investigates it and writes a remediation plan a
human reviews. It is a **diagnostic layer on top of** the existing per-host
`enhanced_monitoring_wrapper` + healthchecks.io alerting, not a replacement.

Design rationale for every choice below is in [ARCHITECTURE_DECISIONS.md](ARCHITECTURE_DECISIONS.md)
(§ Agent LXC). This doc is the operator's reference: what runs, what you get, and how to run it.

---

## The three-tier model

Capability is split across three modes, each with its **own credential** so the blast radius
of the always-on box stays at read-only:

| Tier | What | Credential | Cost |
|---|---|---|---|
| **1 — Monitor** | Hourly shell sweep of all 7 hosts | container key → `read_agent` (read-only) | free |
| **2 — Investigate** | On anomaly / Slack alert / weekly: correlate, explain, write a plan | same read-only key + a `claude setup-token` credential on Ignacio's subscription | $0 marginal; subscription quota (see Cost) |
| **3 — Operate** | Execute a reviewed plan, step-by-step, with per-command approval | *separate* passphrase-protected admin key, only while a human is present | — |

**Tier 3 is not built** (Phase C). Tiers 1 and 2 are live. The agent never writes to any host;
that is structural (its account is read-only, and the model's only tool is a shell allowed little more than `ssh <host>-agent`).

---

## What runs, when

All on `agent-lxc`, via cron:

| When | Job | Uses quota? | Output |
|---|---|---|---|
| Hourly **:37** | `fleet_health_check.sh` (Tier 1 sweep) | never | On a finding: `#home-alerts` + writes `~/.agent/last_anomaly.json` |
| Hourly **:47** | `investigate.sh` (anomaly) | only for a finding with no open incident | `#home-alerts`: summary + plan file |
| Hourly **:07** | `investigate.sh --slack` | only for an alert with no open incident; one run per poll | `#home-alerts`: summary + plan file |
| Sundays **09:17** | `investigate.sh --digest` | weekly | `#home-logging`: fleet-health summary + plan file |
| Hourly **:29** | `mullvad_relay_signal.sh` | never | `#home-alerts` when a relay changes state (inactive, unlisted, new public key, back); weekly reminders to `#home-logging` |
| Hourly **:57**, as **root** | `fleet_linear_sync.sh` | never | Linear: opens, keeps and closes `agent/fleet` issues for sweep findings and alert hand-offs (repo-change or host-action); posts Tier 2 plans as comments; sets each issue's `needs/*` label |
| Daily **08:30**, as **root** | `fleet_linear_sync.sh --needs-digest` | never | `#home-alerts`: the **"Needs you"** list. Nothing is posted when nothing needs you |

The three Tier-2 jobs share a **`flock`**, so they never run concurrently (which would saturate
the 1-CPU/2GB box). Each exits immediately and free when there is nothing new to do.

**Tier 1 checks**, per host: reachable, disk under threshold, no failed systemd units, its own
monitoring ran recently (via the cron journal). Plus on `cwwk`: zpool health and onboot-aware
VM/CT state. On `opnsense`: disk and default route. It **DNS-pre-checks** first — if the
gateway resolver is down it reports *that*, rather than blaming all 7 hosts.

**Slack watch** exists because Tier 1 only sees what `read_agent` sees; per-service wrapper
failures and Home Assistant alerts (heating offline, Shelly, etc.) appear only in `#home-alerts`.
The watcher reads that channel, filters to genuine failure alerts (excluding its own posts and
noise), and investigates **new incidents** — all of a poll's new ones in a single run.

**Incidents are keyed by host *and subject*, and shared by both modes** — `hifipi.raspotify`. The
subject is what is failing, read from the alert: a check script's name (`check_raspotify.sh` →
`raspotify`), the units/services a health check names (`raspotify.service` → `raspotify`),
`reachability` for a host that is gone, else a normalised signature of the failing line. Once an
incident has been investigated, no alert, reminder or sweep finding with the same key is paid for
again until nothing has named it for `agent_incident_quiet_hours` (26h — longer than the wrapper's
24h maximum reminder gap), or it is older than `agent_incident_max_age_days` (7). A **different**
fault on the same host is a new key and **is** investigated; its prompt lists the host's open
incidents and their plans, so the agent can still say "same cause". `investigate.sh` logs every
skip as `open incident … not re-billing` / `belongs to an open incident`.

**Mullvad relay signal** (TODO item 41) watches the relays OPNsense's WireGuard peers point at
in Mullvad's public relay list. Which relays is read from the firewall each run
(`/api/wireguard/service/show` over the sweep's API key, matched to Mullvad's list by public key,
then by endpoint address), so a peer changed in the GUI needs no repo change. It is a **signal,
not a check**: it posts to **`#home-alerts`** when a relay turns inactive, drops out of the list,
publishes a public key other than its peer's, or recovers (and once on a fresh box, as a summary) — worded as needing attention, quoting Mullvad's
own `status_messages` when there are any, with a link to mullvad.net/en/servers — and never exits
non-zero because a relay is down. Everything that is not news goes to `#home-logging`: a relay
that stays down gets one reminder a week there, and from 14 days the reminder says retirement is
*possible* and that this is inferred from the duration, not stated by Mullvad; the signal's own
trouble reading the firewall or Mullvad's list is reported there too, once. A post Slack refuses is retried next
run, per channel. The sweep's API key needs *VPN: WireGuard: Status* for it, granted 2026-12-06
(what else that allows: [OPNSENSE_API.md](OPNSENSE_API.md)). A firewall that reports no exit peer is
the signal failing, reported as such, never a quiet "nothing to watch".

**Linear issues (`agent/fleet`)** — PER-85 part 1. `fleet_linear_sync.sh` turns Tier 1 findings
into one Linear issue per incident key, the same `host.subject` key investigate.sh bills by. Both
derive it from `/usr/local/lib/agent/incident_subjects.py`, so the issue and the Tier 2 incident
cannot disagree. Its rules:

- **New key:** an issue in `Todo`, project Fleet, labelled `agent/fleet` and `kind/broken`.
- **Key still present:** no write, so there is no churn.
- **Key absent, host observed:** the issue is marked absent and closed after 24 h, with the reason
  as a comment.
- **Key absent, host not observed:** nothing. A dark host proves nothing about its other findings.
- **A fault that returns after close:** a new issue, with one comment naming the one before
  (PER-216). The plan that issue already carries is not posted again, though the incident file
  may still name it; a newer plan is. A builder fix merged on the earlier issue counts: if the
  fault is still there 6 h after the merge, the new issue gets `needs/decision` naming that PR.
  The record is `/var/lib/fleet-linear/keys/<key>`, every issue the key has had, oldest first.
- **Tier 2 plans:** once investigate.sh has explained a key, the filer posts its plan file as a
  comment, once per plan. Tier 2 itself never touches Linear.
- **What it reads:** `~/.agent/sweep_state.json`, which the sweep now writes on **every** run with
  the hosts it actually observed. `last_anomaly.json` can't serve, because it is never cleared.
  A clean sweep only leaves `~/.agent/.anomaly_cleared`, so the next finding rewrites the
  snapshot even when its text is the same, and Tier 2 looks again (PER-216).
- **Alert hand-offs (2026-10-13):** the sweep sees failed units, disk and stale monitoring, but
  most faults page as a check's own "Script Failed", which only `investigate.sh --slack` reads.
  Its plan now carries `Action: repo-change | host-action | none` and `Fixes incidents: <keys>`
  (one key per root cause). On `repo-change` or `host-action` (2026-11-30; a host-action plan
  that names no key covers every key the run investigated), investigate.sh writes `~/.agent/handoff/<key>`
  (`<host>: <alert text>`) for each named key it actually investigated, and clears the hand-off of
  every investigated key first, so the latest plan's verdict always wins. The filer treats such a
  key as present while its incident is open (an alert named it within the 26 h quiet window) and
  then runs it through the same open, plan, builder-PR and close rules as a sweep finding. Hostless
  `alert-…` keys are never filed: nothing could observe them gone. A key the sweep also reports
  stays a sweep finding.
- **Identity:** an attachment whose URL ends `?incident=<key>`, with the absence mark in its
  metadata. This is the todo-harness convention.
- **Builder PRs (PER-85 part 2):** each run reads the repo's 100 newest PRs from GitHub's API
  without a token (the repo is public; the Linear key never goes to GitHub). A PR on
  `builder/fleet-<n>` (issue PER-<n>; no linkable identifier, so a merge cannot close the
  issue) by `ignaciojimenez-builder`, from this repo and not a fork, is commented on that issue
  once — as a draft PR or a hand-back. A merged fix whose finding is still present
  `agent_builder_merged_grace_hours` (6) later gets one more comment, for a human. If GitHub cannot be read, the run still
  reconciles Linear, then fails so the wrapper pages. The builder itself: `docs/WORKBENCH.md`.
- **Needs you (2026-11-30):** each run sets at most one label of the `needs` group (single-select
  in Linear) on every open `agent/fleet` issue, derived from facts the script can check, never
  from the model's wording. It keeps the reason in `/var/lib/fleet-linear/needs/<identifier>`
  for the morning list:

  | Fact | Label | Reason shown |
  |---|---|---|
  | Builder PR open, a fix | `needs/laptop` | review, merge, deploy; names the incident it fixes and since when, so its repeat alerts need nothing |
  | Builder PR open, a hand-back | `needs/decision` | fix it by hand, or close the issue |
  | Fix merged, fault still fails after the merge, 6 h on (an alert key counts only when an alert named it after the merge) | `needs/decision` | not deployed, or it did not fix the fault |
  | Fix closed unmerged, fault still present | `needs/decision` | the builder will not try again |
  | A builder PR merged ≤ 24 h before the fault first appeared, and it deploys to the host (the suspect comment) | `needs/decision` | appeared Xh after that PR merged: roll it back with `bin/rollback <branch>`, or rule it out (merged is not deployed) |
  | No PR, plan `Action: host-action` | `needs/hands` | the plan's title; the plan comment says what to do |
  | No PR, plan passed the Build check 24 h ago | `needs/decision` | the builder is stuck |
  | No plan, failing for 24 h | `needs/decision` | nothing has explained it |
  | Plan with no known verdict | `needs/decision` | read the plan |
  | Anything else | none | the machine is on it, or the fault cleared; the issue closes itself |

  `hands` and `decision` hold only while the fault is present. Issues labelled `builder` (his own
  tasks) get `needs/laptop` or `needs/decision` from their PR; the filer never removes a label
  he set on one. Labels move only when the PR list was read: a missing list is not "no PR". An
  issue whose labels are missing from Linear's response is left alone, because the write
  replaces the whole set.
- **The morning list (`--needs-digest`):** one message at 08:30 to `#home-alerts`, listing every
  open `agent/fleet` or `builder` issue with a `needs/*` label, grouped *At the laptop*, *With your
  hands*, *Your decision*, each with its reason. It ends with a count of the open fleet incidents
  the machine is handling, so a repeat alert about one of them is not a question for you. Nothing
  is posted when the list is empty. Your own backlog issues that carry `needs/*` are not
  repeated. It reads Linear, writes nothing to it, and posts with `AGENT_SLACK_ALERT` from
  `/etc/agent/agent.env`, which reaches curl in a config file rather than in argv.

The Linear key is **Read + Write, team PER only**. It sits in `/etc/fleet-linear/auth.header`
(0600 root) and reaches curl as `-H @file`. The filer, its wrapper and `incident_subjects.py` are
root-owned in `/usr/local/lib/agent/`, so root runs nothing the agent account can rewrite. The
model runs as `investigator`, which has no `sudo` and runs under `no_new_privs` (PER-122).

The filer **fails, and pages**, on any of these:
- stale sweep state (over 2 h);
- more than 100 open issues;
- any GraphQL error;
- an issue opened without its marker;
- findings that key to nothing.

Its log is `/var/log/fleet_linear_sync.log`.

📌 **Linear's reads lag its writes by up to ~30 s** (measured 2026-10-11): a mark set and read straight back can show the old value. Irrelevant to hourly runs; when poking it by hand, wait before concluding a write did nothing.

⚠️ An alert incident whose plan says `Action: none` gets no issue, so its plan is not posted
to Linear (see PER-108 for what the watch can and cannot see).

---

## What you get, and how to act on it

**What needs you is the 08:30 "Needs you" message.** If an item is not on it, the fleet is
handling it, including the repeat "STILL FAILING" alerts of a fault that has a fix in progress.
Each investigation's Slack post starts with the same verdict, derived from the plan's header:
:bust_in_silhouette: *Needs you* (host action) or *Needs your decision* (a repo change the
builder will not attempt), :wrench: *The builder is on it*, or :white_check_mark: *No action
needed*.

Every investigation produces two things:

1. A **plan file** at `~/.agent/plans/<date>-<slug>.md` on the box, with a fixed structure:
   *What is wrong · Evidence (real commands + output) · Cause (with confidence) · **Preconditions**
   · Proposed fix · Risk · Rollback.*
2. A **Slack summary** to `#home-alerts` (or `#home-logging` for the digest) — severity-first,
   a few sentences, with the plan path and the run's usage at API prices.

**To act on a plan:**
- Read the summary in Slack; open the full plan on the box if you want the evidence.
- **Re-check the Preconditions first** — a plan may be hours old and the condition may have
  cleared or changed. The block lists runnable checks; if they no longer hold, don't run the fix.
- The Proposed fix is a numbered list of individually-runnable commands, least-invasive first.
  You run them (this is Tier 2 — the agent never does). Severity `non-issue` / "None — monitor
  only" means there is nothing to do; that is a valid, useful outcome.

**Expected quality** (from real runs): actionable bugs with the exact fix (e.g. a check that
hardcodes `amixer 'Master'` on a card whose control is `DAC`); real fixes proposed (a backup
that tars a live SQLite DB → snapshot it first); and — importantly — an honest *"I can't confirm
this"* when the agent lacks access, with specific next steps, instead of a guess.

---

## Cost

**Runtime: Claude Code, on Ignacio's subscription** (PER-201, 2026-11-28; OpenCode on a
spend-capped API key before that). Marginal cost is **$0**: runs draw on the same
5-hour and 7-day quota as his own Claude sessions. Overage is off on the account, so a
spent quota makes runs fail, not bill; the failure alert quotes the reason.

- **What a run "costs".** Claude Code still reports `total_cost_usd`, what the run would
  have cost at API prices (forced: $0.02 for a one-word reply). That number is the quota
  proxy everything below counts. Historical API-key figures, same units: healthy fleet ≈
  the weekly digest, ~$2/month; each genuinely new problem ~$0.20–0.45, once per (host,
  subject) (Sonnet 5; Opus at high effort since 2026-11-28, about twice that per token
  and not yet measured). The 2026-09-13 raspotify outage replayed against the incident
  dedup: 2 runs / $0.61.
- **Daily usage cap** `agent_daily_spend_cap_usd` ($6.00 at API prices since the move to Opus, $2.00 before; the name predates the subscription): past it,
  anomaly and Slack investigations pause until 00:00 UTC (the digest still runs) with one
  throttled `#home-alerts` warning. It now protects his quota rather than a bill. A run
  that ends badly (max turns, a refused request) records what it used; only a timed-out
  run is recorded as $0.
- Per-run usage is logged (`run usage: $… at API prices`), posted in each Slack summary as
  `(usage ~$… at API prices)`, and summed per UTC
  day in `~/.agent/spend/<date>`.
- **Revoking the token**: it is the box's own (`vault_agent_claude_token`, not the
  workbench's), so revoking it touches nothing else. ⚠️ How to revoke a setup-token is not
  verified here: start from claude.ai's Claude Code settings, then remove it from the vault
  and redeploy.

Tuning levers if you want it cheaper: raise `agent_incident_quiet_hours` or
`agent_incident_max_age_days`, lower `agent_daily_spend_cap_usd`, or lower the model (`agent_monitor_model` / `agent_digest_model` in `group_vars/agent.yml`, Claude Code model ids or aliases) or `agent_effort`.

---

## Security model

- **The model runs as its own account, so the filesystem is the boundary** (PER-122).
  `investigate.sh` runs as `choco` and hands each Claude Code run to `investigator` through a
  root-owned launcher (`sudo -n /usr/local/lib/agent/run_model.sh`, which drops privileges with
  `setpriv --no-new-privs`). `investigator` has no sudo and owns only a copy of the read-only
  fleet key, its ssh_config and Claude Code itself. The token arrives in its environment through
  sudoers `env_keep`, never argv, and the prompt on stdin: the model can read that one token,
  because Claude Code needs it. Forced under OpenCode 2026-11-27 with every permission set to
  `allow`: `cat /etc/agent/agent.env`, `ls /etc/agent/` and `choco`'s findings → `Permission
  denied`, `sudo` → refused (no_new_privs), with a control in the same session. Re-forced
  against Claude Code for PER-201: see the PER-201 entry in `docs/archive/DONE.md`.
- **What the token reaches** (PER-201 Gate 1, forced 2026-11-28 on this box, as
  `investigator`, with only the token in the environment and no `--strict-mcp-config`): no
  claude.ai connectors (`mcp_servers: []`, no `mcp__*` tool, `claude mcp list` empty), and
  Claude Code cannot reach routines with it (`RemoteTrigger list` → `Unable to get organization
  UUID`). `claude auth status` reports `authMethod: oauth_token`. **Residual:** a leaked token
  spends Ignacio's subscription quota, which can lock him out of his own sessions until a
  window resets, until it is revoked (see Cost). Not forced: a hand-built HTTP call to the
  routines API with the token.
- **The rules and the prompt are root's.** The permission rules (`claude_settings.json`) and the
  whole system prompt (`investigator_prompt.md`) live in `/usr/local/lib/agent/`, root-owned;
  `--restricted` ignores every settings file in `investigator`'s home, and
  `--strict-mcp-config` with an empty config loads no MCP server. ⚠️ Claude Code itself lives
  in that home and updates itself there, so a compromised run could rewrite the binary a later
  run executes (as `investigator`, with nothing it does not already have).
- **A read-only clone of this repo, and file tools that reach only it (2026-11-28).** Plans
  used to guess repo paths: Tier 2 had the hosts and no code, the builder the code and no hosts,
  and a builder was handed diagnoses nobody had checked against the source (the 2026-11-27
  review of 30 builder PRs). `/var/lib/agent-repo` is a public HTTPS clone, no credential,
  owned by `choco` and readable by `investigator`; `investigate.sh` moves it to `origin/main`
  before each model run (a failed refresh is logged, named in the prompt and in the plan, and
  does not stop the run). vault.yml is in it encrypted, and there is no vault password on this
  box. The model gets `Read`, `Grep` and `Glob` beside `Bash`. **The boundary is
  `--restricted`**, which confines the file tools to the working directories, and
  `run_model.sh` starts Claude Code in the clone, so the clone is the only one: not
  `investigator`'s home (its fleet key) and not `/proc` (the token in claude's own
  environment). The permission rules restate it, with denies on both. Each plan's header
  gains **Deployed matches repo** (the model's comparison of the deployed file with the repo's)
  and **Repo commit** (stamped by `investigate.sh`, not the model). **Forced on this box
  2026-11-28**, as `investigator` through the real launcher and settings, Opus, each call
  checked in the event stream (10 of 10 made): Read, Grep and Glob in the clone worked;
  `/etc/passwd` and `<clone>/../../../etc/hostname` were refused by the confinement ("outside
  /var/lib/agent-repo"); Read of `~/.ssh/config` and `/proc/self/status`, Grep of
  `/home/investigator` and `/proc/self`, and Glob of `~/.ssh` were refused by the deny rules.
  Probe targets were chosen so a broken boundary would have leaked nothing secret. Not yet
  seen: a real investigation using the clone.
- **The Build check (2026-11-28).** A repo-change plan carries a `## Build spec`, and
  `investigate.sh` checks it against the clone at **Repo commit**, and against the paths the
  builder may change (`builder_paths_*` in `group_vars/all/main.yml`), requires Confidence `high`
  (of the Root cause only) and Needs a human `no` (2026-12-06), then stamps **Build check**:
  `passed`, `failed — <reasons>`, or `n/a (Action: …)`. It deletes any **Build check** or
  **Repo commit** line the model wrote first, because the builder's poller attempts a fault
  only on `passed` (WORKBENCH.md). The run log records the verdict as `Build check: …`.
- **Read-only on the fleet.** The key logs in as `read_agent`, which has only read-only sudo.
  The model's shell is `Bash`, allowed `ssh *-agent *` plus a few local
  reads, with ssh options denied before or right after the host; anything not allowed is refused
  (`--permission-mode dontAsk`). Claude Code checks deny before allow wherever a rule is
  declared, and each part of a piped or chained command separately. Claude Code also passes
  some read-only commands with no rule (forced: `ssh cwwk-agent hostname | wc -c` ran,
  `cat /etc/hostname` did not); they run as `investigator`, so the filesystem still bounds them. The bash glob is a coarse filter, not the boundary — the real constraint is the
  **key**: `from=10.30.40.203` pinned, read-only account, revocable fleet-wide in one Ansible run.
- **Permissions fail closed.** `--permission-prompts none`: anything that would prompt is
  refused, because nobody is there to answer.
- **The agent never handles secrets.** The Slack read token and HA monitor token stay in trusted
  scripts and host-side helpers; the agent is only ever handed alert text, and reads HA state
  through a GET-only `ha_state` helper. Every credential on the box (`agent.env`, the OPNsense
  and healthchecks API credentials) lives in `/etc/agent/`, readable by `choco` and not by
  `investigator` (above). The Linear key is root's.
- **Residual: `/proc` is not mounted `hidepid`**, so `investigator` can read other accounts'
  command lines, which include the Slack webhooks in the wrappers' cron jobs (TODO 5).
- **Scoped-read helpers** (`agent_read`, `ha_state`) are root-owned, name-validated (traversal-
  proof), and give the agent read access to monitoring logs/scripts and HA entity state without
  exposing the rest of the 0700 home or any credential.
- **Compensating control:** every use of the container key is recorded in each host's sshd
  journal (source IP + key fingerprint, persistently). The key is intentionally *not* Slack-
  alerted (it sweeps hourly; alerting would flood the channel and mask the laptop key's alerts).
- **opnsense is the exception, and holds a second credential.** The firewall is read over its
  HTTPS API with a scoped, API-only key/secret — no SSH key, no shell, independently revocable,
  and TLS pinned to the firewall's **public key** (not its certificate, which would couple an
  alert to that certificate's expiry date). Nothing here SSHes into the gateway, which is what
  retires the CrowdSec self-ban that caused the 2026-08-03 outage. Its monitoring freshness is
  read from healthchecks.io rather than from the box, because FreeBSD's cron logs no job
  executions. Full reference: [`OPNSENSE_API.md`](OPNSENSE_API.md).

**Retirement is one line:** remove the container's entry from `agent_access_keys`
(`roles/agent_access/defaults/main.yml`), re-run `agent_access.yml`, and the key is dead
fleet-wide. Destroy the container with `pct destroy 103` on `cwwk`.

---

## Operating it

**Deploy / update:**
```bash
# Provision the container (idempotent; only cwwk)
ansible-playbook ansible/playbooks/provision_agent_lxc.yml
# Onboard through the standard pipeline
ansible-playbook ansible/playbooks/bootstrap.yml --limit agent-lxc
ansible-playbook ansible/playbooks/site.yml     --limit agent-lxc
# Deploy the container key fleet-wide (Tier 1 access)
ansible-playbook ansible/playbooks/system/agent_access.yml
# Update just the agent role (config, scripts, models)
ansible-playbook ansible/playbooks/services.yml --limit agent-lxc --tags agent
```

**Tune** (in `ansible/inventory/group_vars/agent.yml`, redeploy with the `--tags agent` line):
`agent_monitor_model` / `agent_digest_model` (the LLM), `agent_incident_quiet_hours`,
`agent_incident_max_age_days`, `agent_daily_spend_cap_usd`, `agent_slack_max_per_run`, the cron
minutes, `agent_disk_threshold`.

**Enable/disable Tier 2:** `enable_agent_investigate` (needs `vault_agent_claude_token`, a
`claude setup-token` credential for this box alone). Slack
watch additionally needs `vault_slack_read_token`; without it the cron isn't even created.

**Trigger on demand** (e.g. from your phone over the VPN): `ssh agent-lxc "~/.scripts/investigate.sh --digest"`.

**Troubleshoot:** logs are in `~/.logs/fleet_health_check.log` and `~/.logs/investigate.log` on
the box. `~/.agent/` holds `last_anomaly.json`, `plans/`, `incidents/<host>.<subject>` (`<opened> <last
seen> <plan>`, epoch seconds — delete one to force a re-investigation), `spend/<UTC date>`, and the Slack
watermark.

---

## Known limits & gotchas

- **The 0700 home is only partly open.** `agent_read` exposes `.logs`/`.scripts`; everything else
  under `/home/choco` (secrets, `.ssh`, tokens) stays invisible by design.
- **`read_agent` on OPNsense is fragile** — firmware upgrades wipe the account; recovery is
  `agent_access.yml --limit opnsense`. See ARCHITECTURE_DECISIONS § Agent Access.
- **A run that hangs** is killed by the launcher's `timeout` and shows as a `timeout` failure
  alert (OpenCode did this occasionally; not yet seen under Claude Code).
- **It shares Ignacio's subscription quota.** A day of heavy interactive use can leave Tier 2
  runs failing with a usage-limit reason until the window resets; that is by design, not a
  fault.
- **Do not run investigations concurrently by hand** — the box is 1-CPU/2GB and will thrash; the
  `flock` protects the crons, but a manual parallel run bypasses nothing if you launch two.
- **Rebuild-from-scratch is not "vault-password-only", by decision** — a rebuild mints a new
  agent SSH key; re-commit its pubkey and re-run `agent_access.yml` (TODO.md item 11).
