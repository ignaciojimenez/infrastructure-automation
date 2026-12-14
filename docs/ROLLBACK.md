# Rolling back a factory change

**Status, 2026-12-12: increment 1, the rig revert check (§ 3), is accepted
live on CT 199 (PER-221). Increments 2–4 are built and unit-tested, not yet
proven live: the builder running the check and writing a `## Roll back`
section (§ 3), `bin/rollback` (§ 2), and the filer naming the suspect (§ 1).** Each claim
about how things work today cites the file it was read from. Everything else
is a proposal and is labelled as one.

The factory takes a fault or a task all the way to a deploy command
([WORKBENCH.md](WORKBENCH.md), [AGENT_LXC.md](AGENT_LXC.md)). Nothing in it
covers the next step: a merged, deployed change that breaks a host. Today that
is a revert by hand, worked out under pressure.

**The recommendation:** roll forward through git. Revert the merge, sign it,
and run the PR's own deploy commands again. Before the PR is merged, the rig
checks that a revert really returns a host to `main` and lists what it would
leave behind. The PR shows that list, so the cost of undoing a change is known
before it ships.

---

## What exists today, and the gap

- **The loop only checks the fault it was built for.** The PR says the fix
  holds once its incident key stops appearing
  (`scripts/services/workbench/fleet_builder_run.sh.j2:622-623`). The filer
  comments once if that key is still there 6 h after the merge
  (`scripts/services/agent/fleet_linear_sync.sh.j2:589-599`,
  `agent_builder_merged_grace_hours: 6` in
  `ansible/roles/services/agent/defaults/main.yml:356`).
- **A fix that breaks something else looks like an unrelated fault.** A new
  incident key gets a new `Todo` issue (AGENT_LXC.md:86). Nothing connects it
  to the merge that caused it. Tier 2 is shown the host's open incidents
  (AGENT_LXC.md:63-64), but not the recent merges.
- **Nothing records what is deployed where.** No playbook writes a deploy stamp
  to a host (no match for a deploy marker or commit stamp in `ansible/`,
  `scripts/` or `bin/`). The filer's 6 h clock starts at the **merge**
  (`fleet_linear_sync.sh.j2:591`), and that is a stand-in for the deploy.
- **Tier 2 plans already have a `## Rollback` section**
  (`ansible/roles/services/agent/templates/investigator_prompt.md.j2:132-133`).
  It covers the host commands in a plan, not a merged repo change.
- **Builder merges are real merges with a predictable subject.** `git log`
  on main shows two-parent merges titled `Merge builder/<branch> …` (10 of the
  last 200 merges). That is what makes a scripted revert safe to aim.

---

## 1. Detection: what sees a bad deploy, and how fast

| What broke | Signal that sees it | Latency | Source |
|---|---|---|---|
| The deploy itself (`failed>0`, or a second run not `changed=0`) | the Ansible recap, on the laptop, while he watches | at once | PR body: "Run each command twice" (`fleet_builder_run.sh.j2:613`) |
| A service or unit on a Debian host | `system_health_check.sh`, every 15 min; the wrapper alerts on a new or changed failure straight away, to `#home-alerts` | ≤ 15 min | `ansible/playbooks/tasks/deploy_monitoring.yml:48-64`; `scripts/common/enhanced_monitoring_wrapper:598-610` |
| A check's own "Script Failed" | wrapper alert, then the Slack watch at :07, Tier 2, a hand-off, and the filer at :57 | alert ≤ the check's interval; issue ≤ ~2 h | AGENT_LXC.md:37, 96-106 |
| Unreachable host, a failed systemd unit, a full disk | Tier 1 sweep at :37, filer at :57 | ≤ 1 h to Slack, ≤ 1.5 h to an issue | `ansible/roles/services/agent/defaults/main.yml:23,336`; `fleet_health_check.sh.j2:196-214` |
| The host's monitoring stopped running (broken cron or wrapper) | sweep wrapper-freshness | **26 h** | `ansible/inventory/group_vars/agent.yml:100`; `fleet_health_check.sh.j2:216-225` |
| The fix did not hold (same incident key) | filer, 6 h after the merge, then `needs/decision` on the 08:30 list | ≥ 6 h | `fleet_linear_sync.sh.j2:686-690`; AGENT_LXC.md:125 |
| A check that went quiet because it was muted, not fixed | **nothing** | never | WORKBENCH.md:363-367 |

Faults get seen. The weak spot is **attribution**: an alert about a new fault
says nothing about the merge an hour earlier.

**The filer names the suspect (built 2026-12-12, unit-tested, not yet proven
live).** On each run, every open issue whose fault is present is checked
against the builder PR list the filer already reads. A builder PR is a suspect
when it merged in the last 24 h (`agent_builder_suspect_window_hours`), before
the fault was first seen, and its "Deploy, then check" block reaches the host:
a `services.yml --limit` naming it, or `deploy_monitoring.yml`, which reaches
every host (with `--tags proxmox|opnsense`, only that play's hosts). First seen
is the earliest of the issue's creation and an incident that is still open. A
hand-back, a block that names no host, and the key's own fix are never
suspects. The filer comments once: *"Appeared Xh after PR #N merged, and that
PR deploys to H. To roll back: `bin/rollback <branch>`"*, naming every suspect,
newest first, because merges land in batches (#60 and #62 merged in the same
second). The issue then gets `needs/decision`. Only the last "Deploy, then
check" heading is parsed, because a model's summary can quote commands (PR #62
does). The comment says *merged*, not *deployed*, because nothing records
deploys. For an alert key, first seen is when the incident opened, which is
when Tier 2 ran, up to about an hour after the first alert; a merge inside
that hour can be named wrongly (not tested).

## 2. Mechanism: revert the merge, then redeploy

```sh
bin/rollback builder/fleet-120     # makes the revert branch; prints the next steps
git ms revert/builder/fleet-120    # signed merge to main, one tap
# then the original PR's "Deploy, then check" commands, each run twice
```

`bin/rollback <branch>` (built 2026-12-12, unit-tested; not yet used on a real
rollback, dry-run against PR #60):

1. Reads the PR with `gh pr view <branch> --json state,number,headRefOid,body`,
   and refuses unless it is `MERGED`.
2. Fetches origin, then finds the first-parent merge on `origin/main` whose
   second parent is the PR's head. It refuses if there is none (a squash or
   rebase merge), more than one, or if main already holds
   `This reverts commit <merge>`.
3. Commits `git revert -m 1 --no-edit <merge>` on a new local branch
   `revert/<branch>`, made in a temporary worktree so the caller's checkout is
   never touched. Signing is forced off. It refuses if the branch already
   exists; on a conflict it creates nothing and says so.
4. Prints, in order: the PR's `## Roll back` section (🔴 lines, outcomes, the
   *Revert leaves behind* list) with a note to commit `state: absent`
   tombstones for each listed item on the revert branch first; then
   `git ms revert/<branch>` and `git push origin main`; then the PR's
   "Deploy, then check" block, verbatim.

It never signs, pushes, deploys or runs ansible. Sections are read only outside
code fences, because a builder PR quotes its Tier 2 plan, which has its own
`## Rollback`. Test: `tests/unit/bin_rollback_test.sh`.

**Why this mechanism.** Main stays the truth. The repo rule is that hosts are
never edited directly (AGENTS.md:113). Main cannot be reset: the ruleset
blocks force pushes (ARCHITECTURE_DECISIONS.md:511). And the redeploy command
is already worked out from the paths the change touches. Rejected:
- **Hand-editing the host.** It is fast, and the next deploy brings the bad
  change straight back.
- **Deploying an old commit without a revert.** Hosts and main then disagree,
  and the next deploy from main breaks the host again.

### What a revert does not undo

A revert takes a task out of the playbook. It does not take its effect off the
host. Ansible makes the host match what the playbook says, and it never
removes what the playbook has stopped mentioning.

| A change that… | After the revert | Standard remedy |
|---|---|---|
| edits an existing file, template or variable | restored | none needed |
| creates a file at a new path | stays | the revert commit adds a `state: absent` task, as `deploy_monitoring.yml:66-80` already does for dead scripts |
| adds a cron entry | stays (cron entries are keyed by `name`, AGENTS.md:55) | `state: absent`, same name |
| adds a systemd unit or timer | stays, and stays enabled | stop and disable it, then remove the file |
| installs a package, or upgrades one (`state: latest`) | stays; no downgrade | accept it, or pin a version explicitly; never undone silently |
| moves a Home Assistant image | not a repo concern: versions move only through `update_ha`, which has its own rollback | `ansible/roles/services/homeassistant/tasks/main.yml:160-168` |
| writes service data (HA `.storage`, databases, a `force: false` seed) | git cannot reach it | restore from backup ([BACKUP_AND_RECOVERY.md](BACKUP_AND_RECOVERY.md)) |
| touches the deploy path itself (sshd, sudo, `authorized_keys`, networking) | a revert needs the path it may have broken | console recovery; these paths already land under **No command derived** (WORKBENCH.md:412): deploy them by hand, one host first, with a session left open |

The `state: absent` tasks are tombstones. They clash with **No dead code**
(AGENTS.md:28) only until every host reports them `ok`. Then they are deleted,
like any other cleanup.

## 3. Flagging it before the merge

**The rig revert check (built 2026-12-06, proven live 2026-12-12, PER-221).**
`tests/rig_loop.sh --revert-check <base>` runs on one fresh container:

1. Converge `<base>` (main as it was at the start of the attempt, exported
   with `git archive`, so the working tree is never touched). This must
   report `failed=0`. Snapshot it (S0).
2. Converge the attempt. Its result is reported, not required. Snapshot it,
   and print S(change) − S0 as `change:` lines.
3. Converge `<base>` again. This must report `failed=0`. Snapshot it again (S1).

**S1 − S0 is what a revert leaves behind**, printed as `leave-behind:` lines
(`added`, `changed` or `removed`, then the record). The snapshot
(`tests/lib/rig_snapshot.sh`) holds the path and sha256 of every file, the
target of every link, and every directory under `/etc`, `/usr/local`, `/opt`
and `scripts_dir`. Enabled units are links under `/etc/systemd/system`, and
`/etc/cron.d` is under `/etc`. On top of those: each user's crontab entries,
keyed by their Ansible name, installed packages with versions, and failed
units. Logs and state live outside those paths. Ansible's own `backup: true`
copies are left out, because the revert makes them when it restores a file.
A snapshot that lists no package fails the run, so it can never pass as a
clean revert. The `change:` lines exist for the same reason: an empty
leave-behind list is evidence only when they show the change was seen.

**What the snapshot cannot see:** file mode and ownership; anything outside
those paths (`/var/lib`, `/srv`, the rest of the home directory, Docker
volumes, service data); running processes; a unit that is inactive without
having failed; package changes between two converges that the change did not
cause (an upgrade published mid-run would show up as noise).

**The builder runs it (built 2026-12-12, unit-tested, not yet proven live).**
After the rig passes, `fleet_builder_run.sh` runs `rig_loop.sh --revert-check
<base>` once per function it converged, on that function's container, with
`<base>` the main commit the attempt started from (`$JOB/base`). With no
function, it checks the base rig, but only when the change deploys something.
The PR gains a `## Roll back` section after *Deploy, then check*, written by
the harness and never by the model. It holds the `bin/rollback <branch>` line
and one line per target:
- *revert verified clean on the rig*; a clean result where the snapshot saw
  nothing the change did says it "shows little";
- *the revert leaves N thing(s) behind*, with a `Revert leaves behind:` list,
  one `- <target>: `<record>`` item each, redacted like `failure.md`, at most
  40;
- *revertibility not checked*, with the reason: a function not in
  `builder_rig_functions`, a change that only touches tests and docs, a rig
  error, a run with no verdict, or a spent time budget.

A 🔴 line opens the section when main does not converge again.

**It flags and does not fail.** No outcome fails the attempt or hands it back.
Adding a cron entry is a legitimate change, and some changes are one-way on
purpose; main failing to converge again is also what a deliberate one-way
change (a package upgrade, a migration) looks like. Whether a change is worth
its undo cost is his call at review time. One budget,
`builder_revert_timeout_seconds` (2700 s), covers all of an attempt's revert
checks and is added to the service's `TimeoutStartSec`, so a slow check is
reported "not checked" and never kills the attempt. Cost: about 5 min for the
base rig (measured on 2026-12-12), an estimated 8 to 12 min for a function,
longer for a heavy first converge.

**The rig is main's, not the attempt's (PER-234, 2026-12-12).** `tests/` is
not a forbidden path, because an attempt must add tests, so an attempt could
once edit `tests/rig_loop.sh` or `tests/lib/rig_snapshot.sh` and be judged by
its own copy. The harness now exports those two and `tests/lib/no_vault_pass.sh`
from the commit the attempt started from (`$JOB/base`), and runs that copy with
`--tree <worktree>`: main's rig converging the attempt's tree, for the rig PASS
and the revert check alike. A base it cannot read fails the attempt as a rig
error; the worktree's copy is never run instead. A change that edits one of
these files says so in the first line of its PR, because its own edit was
never run. Still open: the attempt's code runs as the builder account (its
unit tests, Ansible plugins and lookups in the converge), so a deliberately
hostile change could tamper with the judge while it runs; closing that needs
the rig under an account of its own.

**The unit runner is main's too (PER-237, 2026-12-12).** It was
`tests/run_unit_tests.sh`, so an attempt could make it exit 0 and pass the unit
verdict, in the builder and in CI on its own PR. It is now
`scripts/ci/run_unit_tests.sh`, a path the builder may not change, like
`scripts/ci/lint.sh`: an attempt that edits it is refused, and every copy that
judges an attempt is main's. It still runs every `tests/unit/*_test.sh` in the
attempt's tree, so new suites need no runner change. A builder change to how
suites run is refused rather than flagged: it is a human change. Still open:
an attempt can weaken a suite it is judged by, or `tests/lib/render_j2.py`,
which most suites render their template with. Both show in the diff, by name.

The rig's limits carry over: it is Debian on x86 with a fake vault. It cannot see Pi hardware, OPNsense or real data
(ARCHITECTURE_DECISIONS.md, § Test Environments).

## 4. Who does what

| Step | Who | Why |
|---|---|---|
| Detect, and name the suspect PR | the filer, unattended | it already reads both the faults and the PR list |
| Show the cost of undoing a change, before the merge | the builder, unattended (§ 3) | it already runs the rig |
| Revert, sign, push, deploy | **Ignacio, from the laptop** | the workbench has no signing key and no vault (WORKBENCH.md:461-468); the vault password is in macOS Keychain (TESTING_GOALS.md:66) |
| Confirm it took | sweep and alerts go quiet; the filer closes the new issue after 24 h absent | the same rule as for a fix (AGENT_LXC.md:88) |
| The original fault, now back | his decision: the builder never retries a finished issue (WORKBENCH.md:303-307); `rm /var/lib/fleet-builder/issues/PER-<n>` lets it try again (WORKBENCH.md:445) | looping the builder on its own failed fix is what that rule prevents |

**Rejected: the builder opens a revert PR unattended.** Deploying the revert
needs the laptop anyway, so a ready-made branch saves him one command. It
would also be one more PR to review, in a flow where his own merges use none
(ARCHITECTURE_DECISIONS.md:511). The useful parts are the attribution and the
leave-behind list, and both are ready before he needs them.

## 5. Proving the rollback works

Run this on the rig (CT 199, from the workbench), never on the fleet. It forces
both outcomes.

1. **The bad deploy.** On a throwaway branch, change a role that the rig
   converges in three ways: (a) add a cron entry under a new name, (b) add a
   template at a new path, (c) point a unit the role manages at a command
   that fails, so the role's own check goes red.
2. **The revert check, run against that branch.** Expect main to converge
   again with `failed=0`, the unit from (c) to be active again (content
   changes are undone), and the leave-behind list to show **exactly (a) and
   (b)**. Anything more is snapshot noise to fix first.
3. **Control.** A branch with only (c). Expect an empty leave-behind list.
4. **The remedy.** Add `state: absent` tombstones for (a) and (b) to the
   revert. Expect an empty list.

**Live acceptance for increment 1: `tests/revert_check_acceptance.sh`.** It
runs steps 1–4 on CT 199 from the workbench, on the base rig (`site.yml`, no
`--function`). The fixtures are four throwaway commits in a temporary worktree,
never on a branch. Each is one play appended to `site.yml`, limited to
`testlxc`:

| Commit | Contents |
|---|---|
| base | `rig-revert-probe.service` running `/bin/sleep infinity`, restarted (with a daemon-reload) whenever its file changes |
| planted | base, with the unit's `ExecStart=/bin/false`; a cron entry `rig-revert-plant` for the infrastructure user; `/etc/rig-revert-plant.conf` |
| control | base, with only the unit's `ExecStart=/bin/false` |
| tombstones | base, plus `state: absent` for that cron entry and that file |

The probe unit lives in the fixture, so the result depends on no real role's
handlers: `audio_streaming`, for one, skips its unit restarts in a test
environment (`roles/services/audio_streaming/handlers/main.yml`). The file is
written with `copy: content:` instead of a template file. To the snapshot, both
are just a file at a new path. It runs three checks and passes only if all hold:

| Run | Expect |
|---|---|
| planted against base (`--keep`) | PASS; `leave-behind:` is exactly the cron entry and the file; `change:` shows the unit failed; `systemctl is-active` says `active` afterwards |
| control against base | PASS; nothing left behind; `change:` shows the unit failed |
| planted against tombstones | PASS; nothing left behind; `change:` shows the plants |

Logs go to `~/revert-acceptance-<time>/`, redacted, ready to attach to the
issue. It took 15.4 min on 2026-12-12: three runs of about 5 min each (cwwk's
`rig_ct` log).

---

## First increment: the Linear issue (filed and done as PER-221)

**Built 2026-12-06 on `feat/rig-revert-check`**: `rig_loop.sh --revert-check`,
`tests/lib/rig_snapshot.sh`, the stubbed unit test and the live acceptance
script. Filed and done as PER-221: the acceptance passed on CT 199 on
2026-12-12, with nothing left behind beyond the planted entries.

**Title:** Rig: prove a revert returns a host to main (`rig_loop.sh --revert-check <base>`)

**Scope:** the rig only. No changes to the builder, the filer or the PR body.
Before building, add the goal to [TESTING_GOALS.md](TESTING_GOALS.md) under
goal 1, as that file requires (TESTING_GOALS.md:169-171).

**Acceptance test:** steps 1–4 of § 5, run on CT 199 from the workbench, with
logs attached. The planted branch reports exactly its two leave-behinds; the
control reports none; main converges again with `failed=0` and the broken unit
is active again; with tombstones added, the list is empty.

**Increments 2–4 built (2026-12-12):** the builder's `## Roll back` section
(§ 3), `bin/rollback` (§ 2), and the filer naming the suspect PR (§ 1). Each
is proven live by its first real case.
