# Rolling back a factory change

**Status: proposed, 2026-12-06. None of it is built.** Each claim about how
things work today cites the file it was read from. Everything else is a
proposal and is labelled as one.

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

**Proposed: the filer names the suspect.** When the filer opens a new issue for
host H, it looks at the PR list it already reads (`fleet_linear_sync.sh.j2:462-481`).
It picks out a builder PR merged in the last 24 h whose "Deploy, then check"
block names H in a `--limit`, or runs `deploy_monitoring.yml`, which reaches
every host. If it finds one, it comments: *"Appeared Xh after PR #N merged,
and that PR deploys to H. To roll back: `bin/rollback builder/fleet-N`."* It
also sets `needs/decision`, as one more row in the facts table
(AGENT_LXC.md:121-131). Parsing that block is reliable because it is the
harness's own output, never the model's (WORKBENCH.md:399-401). The comment
says *merged*, not *deployed*, because there is no record of deploys.

## 2. Mechanism: revert the merge, then redeploy

```sh
bin/rollback builder/fleet-120     # proposed; prints the next two steps
git ms revert/builder/fleet-120    # signed merge to main, one tap
# then the original PR's "Deploy, then check" commands, each run twice
```

Proposed `bin/rollback <branch>`:

1. Read the PR's head commit and body with `gh pr view <branch>`.
2. Find the first-parent merge on main whose second parent is that head commit.
3. Run `git revert -m 1 --no-edit` on a new branch, `revert/<branch>`.
4. Print the `git ms` line, the PR's deploy block, and the PR's
   *Revert leaves behind* list (§ 3).

It does no signing and no deploying. It is one short line for him or his
session to run.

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

## 3. Flagging it before the merge (proposed)

**The rig revert check.** After `rig_loop.sh` passes, the builder runs one
more fresh container:

1. Converge main as it was at the start of the attempt, then snapshot it (S0).
2. Converge the attempt.
3. Converge main again. This must report `failed=0`. Snapshot it again (S1).

**S1 − S0 is what a revert leaves behind.** The snapshot covers crontabs,
`/etc/cron.d`, enabled unit files, `dpkg-query -W`, and the path and sha256
of every file under `/etc`, `/usr/local`, `/opt` and the infrastructure user's
scripts directory. Logs and state files are left out.

The PR gains a `## Roll back` section, worked out by the harness like the
deploy section and never written by the model. It holds:
- the `bin/rollback` line;
- one of: *revert verified clean on the rig*, the list of what the revert
  leaves behind, or *revertibility not checked*. The last applies to a
  function that is not in `builder_rig_functions` (WORKBENCH.md:390-397);
- a 🔴 line if main does not converge again after the change.

**It flags and does not fail.** Adding a cron entry is a legitimate change,
and some changes are one-way on purpose. Whether a change is worth its undo
cost is his call at review time. The rig's limits carry over: it is Debian on
x86 with a fake vault. It cannot see Pi hardware, OPNsense or real data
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

---

## First increment: candidate Linear issue (not filed)

**Title:** Rig: prove a revert returns a host to main (`rig_loop.sh --revert-check <base>`)

**Scope:** the rig only. No changes to the builder, the filer or the PR body.
Before building, add the goal to [TESTING_GOALS.md](TESTING_GOALS.md) under
goal 1, as that file requires (TESTING_GOALS.md:169-171).

**Acceptance test:** steps 1–4 of § 5, run on CT 199 from the workbench, with
logs attached. The planted branch reports exactly its two leave-behinds; the
control reports none; main converges again with `failed=0` and the broken unit
is active again; with tombstones added, the list is empty.

**Next increments, in order:** the builder's `## Roll back` section (§ 3),
then `bin/rollback` (§ 2), then the filer naming the suspect PR (§ 1).
