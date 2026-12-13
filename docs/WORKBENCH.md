# The workbench container

**What it is:** an always-on box on `cwwk` (CT 104, `10.30.40.207`) running
`claude remote-control` under `tmux` — a persistent server that accepts
multiple concurrent sessions, reachable from the phone. It is where code gets
written when the laptop is shut.

⚠️ **`claude remote-control` (subcommand) is not `claude --remote-control`
(flag).** The subcommand is a server: `--capacity` sessions at once, one
pre-created so there is somewhere to type immediately. The flag is a single
session — what the subcommand calls `--spawn=session`, which exits when that
session ends. The flag was deployed here first, and the phone got exactly one
session with no way to branch another. The subcommand does not appear in
`claude --help`'s command list; `claude remote-control --help` documents it,
and `rc` is an alias.

`--spawn` defaults to `same-dir` because worktree mode *requires the served
directory to be a git repository*, and `~/Workspaces` holds the repos rather
than being one. Point it at a single checkout to get per-session worktree
isolation, at the cost of reaching only that repo; `w` toggles at runtime.

**What it is not:** anything that can touch the fleet. See
[Deliberate absences](#deliberate-absences).

Built by [PER-66](https://linear.app/lacopadeeuropa/issue/PER-66). Operator
reference for `agent-lxc` is [AGENT_LXC.md](AGENT_LXC.md); this is its
counterpart for the box that writes rather than the one that watches.

---

## Two accounts, and why

| Account | Owns | Has |
|---|---|---|
| `choco` | this repo's convergence — monitoring in `~/.scripts`, `~/.logs` | full sudo, as on every fleet host |
| `builder` | dotfiles' home — shell, agent context, Claude Code, `~/Workspaces` | **no general sudo**; may control its own unit only |

They are split because **two systems converge this box's `$HOME` from git** and
their surfaces overlap: `~/.scripts` (monitoring vs dotfiles' user-bin dir),
`~/.config/opencode/AGENTS.md` (a templated file vs a symlink) and
`~/.local/bin`. Renaming any one of them fixes that one and leaves the next to
be discovered on a host, after deploy. Separate accounts remove the shared
namespace instead.

⚠️ **You will land as `choco` when you `ssh workbench-lxc`.** The agent runs as
`builder`, so anything about the session — auth, its config, its repos — needs
`sudo -u builder -H` or a direct `ssh builder@10.30.40.207`. This trips people
up once; it is the single most common source of confusion on this box.

---

## First-time setup: the one step Ansible cannot do

Everything else converges from `services.yml`. **Remote Control login does
not**, and cannot be made to.

The vaulted `CLAUDE_CODE_OAUTH_TOKEN` (from `claude setup-token`) authenticates
**API calls** — `claude -p 'hello'` works with it and nothing else, which is
what unattended builds need. It is **not** an account login. With it set and
working, `claude auth status` still reports `loggedIn: false`, and the session
shows *"Remote Control disconnected — /login"*. The account login requests
scope `user:sessions:claude_code`, which a setup-token credential does not
carry.

🔴 **And it must not be in the service's environment.** Setting
`CLAUDE_CODE_OAUTH_TOKEN` for the unit puts Claude Code into API mode — the
banner reads *"Claude API"* — which **overrides** the account's claude.ai
login. Remote Control then refuses outright: *"Remote Control disconnected —
Claude.ai login was rejected"*. That is why the phone saw no session at all
even after a successful `claude auth login`. The unit deliberately passes no
credential; the login on disk is enough, and survives reboots.

The token stays in `/etc/claude-remote-control.env` for unattended `claude -p`
work, which genuinely does want API mode. Set it per invocation, never on the
session.

So Remote Control needs one browser round trip, **once per box** — not per
session, and it survives restarts and reboots, until its end date (known
issue 6):

```sh
ssh builder@workbench-lxc        # NOT choco — the session belongs to builder
claude auth login                # prints a URL, waits for a code
# open the URL in any browser, approve, paste the code back
sudo systemctl restart claude-remote-control
```

That last line works because `builder` is granted exactly four sudo commands,
all against its own unit. Before that grant existed this needed a second SSH
session as `choco`, which is precisely the friction it removes.

Confirm it took:

```sh
claude auth status               # expect loggedIn: true, authMethod: claude.ai
```

Then check the session is actually connected — **not just running**:

```sh
tmux capture-pane -p -t workbench | grep -v "^[[:space:]]*$" | tail -5
```

A healthy pane shows:

```
·✔︎· Connected · Workspaces · HEAD
    Capacity: 1/16 · New sessions will be created in the current directory
```

`Connected` plus a capacity line is the server running. `/rc failed`, *"Remote
Control disconnected"*, `Claude API` on the model line, or any `(y/n)` prompt
means it is not usable from the phone — whatever systemd and the health check
say.

---

## Why "running" is not "working" here

Three separate times this box looked healthy and was not:

0. **A token that looked like help.** `CLAUDE_CODE_OAUTH_TOKEN` in the unit
   forced API mode and had Remote Control reject the subscription login. The
   service was `active`, authenticated, and useless.
1. **The theme picker.** Claude Code runs a first-launch TUI until
   `hasCompletedOnboarding` is set in `~/.claude.json`. Under systemd nobody
   answers it. The unit was `active`, the process was running, the health check
   said OK — and the session sat on a menu. The theme in `settings.json` does
   not suppress it; that flag is separate.
2. **The trust prompt.** Past the picker, the next launch stops on *"Is this a
   project you trust?"* — per-directory state under `projects`.
3. **The fullscreen-renderer upsell**, a third prompt, counted by
   `fullscreenUpsellSeenCount`.
4. **"Enable Remote Control? (y/n)"** from the subcommand itself, tracked by
   `remoteDialogSeen`. Note `hasUsedRemoteControl` is *not* the gate — Claude
   Code sets that itself the moment the server starts, so a check keyed on it
   passes while the prompt is still on screen.
5. **No login.** All gates passed, prompt reached, and Remote Control still
   refused because the account was not signed in.
6. **The login has an end date.** A claude.ai login has a time limit, and
   using Claude Code doesn't extend it; when it ends, Claude Code deletes the
   saved login. A running `claude remote-control` keeps working for about a day
   on its own connection credential, so the end showed up at the next start:
   on 2026-10-27 the server exited on its own, and on 2026-12-11 the 04:00
   reboot exposed it. It was not the reboot: three reboots in November kept
   the login. `remote_control_login_probe.sh` runs as `builder` before each
   start and hourly (`claude-login-probe.timer`), and records
   `claude auth status`'s `loginExpiresAt` (Claude Code 2.1.318+) in
   `/run/claude-remote-control/login-expiry`. The check pages 10 days before
   that date, once it has passed, when it is unknown, and when the probe stops,
   so a login that disappears early pages within the hour. Fix:
   `ssh builder@<host>`, then `claude auth login`; the page clears at the next
   hourly probe, or at once after `sudo systemctl restart
   claude-remote-control`. The vaulted setup-token can't replace this login:
   the docs say it "can't establish Remote Control sessions".

The config gates are pre-answered by the role. The login cannot be.

**A healthy pane reads `Connected` plus a `Capacity: n/16` line** (above).
`Claude API` anywhere means the token is leaking into the session's
environment; any prompt or `/rc failed` means it is not usable from the phone,
whatever systemd says.

📌 **The health check proves the process exists, not that the session is
usable.** `check_remote_control.sh` looks for a `claude` process owned by
`builder` and a tmux server hosting the session. All three failures above would
have passed it. Treat a green heartbeat as "the box is up", not "the phone can
reach it".

---

## Login noise you can ignore

Two cosmetic things on `ssh builder@workbench-lxc`, both stock Debian rather than
anything this repo does — checked against `cobra`, which behaves identically:

- **The Debian banner prints twice.** `/etc/pam.d/sshd` has two `pam_motd`
  lines: one for `/run/motd.dynamic` (the kernel line) and one for
  `/etc/motd` (the warranty text). Unrelated to the agent, which runs under
  systemd and never starts a login shell.
- **`tput: unknown terminal "xterm-ghostty"`.** Ghostty's terminfo is not in
  Debian 13's `ncurses-term`, which is already installed and does not carry
  it, so `.bashrc`'s colour probe fails. Harmless, and the session itself is
  unaffected.

  Zero-risk fix, laptop-side, in `~/.ssh/config`:

  ```
  Host workbench workbench-lxc 10.30.40.207
      SetEnv TERM=xterm-256color
  ```

  The alternative is shipping the entry to the fleet
  (`infocmp -x xterm-ghostty` exports ~4 KB), which would fix every host but is
  a change to every host — worth doing deliberately, not as a side effect of
  this container.

---

## Everyday operations

```sh
# health, as the check itself sees it
ssh workbench-lxc '~/.scripts/check_remote_control.sh'

# what the session is doing
ssh workbench-lxc 'sudo -u builder -H env HOME=/home/builder tmux capture-pane -p -t workbench | grep -v "^[[:space:]]*$" | tail -20'

# attach to the very session the phone drives (as builder)
ssh builder@workbench-lxc -t 'tmux attach -t workbench'

# restart it
ssh builder@workbench-lxc 'sudo systemctl restart claude-remote-control'
```

Repos live in `/home/builder/Workspaces`, which is also the session's working
directory. Clone over **HTTPS** — the stored git credentials apply and this box
has no SSH key to GitHub by design.

---

## The test loop

**Why it is here.** A cloud session can clone, edit and open a PR. What it can
never do is reach this LAN and prove a change converges on a real host. That is
the one thing this box has that a cloud session does not — a loop that only
ran on the laptop would leave it a worse cloud session.

```sh
cd ~/Workspaces/infrastructure-automation
tests/rig_loop.sh                       # site.yml against a fresh CT 199
tests/rig_loop.sh --deb12               # CT 198, the Pis' Debian 12
tests/rig_loop.sh ansible/playbooks/services.yml
tests/rig_loop.sh --keep                # leave it up to poke at
tests/rig_loop.sh --deb12 --function media   # also deploy a function's role
tests/rig_loop.sh --revert-check origin/main # main, this tree, main again
```

`--revert-check <base>` asks what reverting this tree would leave on a host:
it converges `<base>`, the tree, then `<base>` again on one fresh container,
and prints the difference as `leave-behind:` lines. It requires the second
`<base>` converge to pass, not the list to be empty
([ROLLBACK.md](ROLLBACK.md#3-flagging-it-before-the-merge) § 3). Accepted
live on CT 199 on 2026-12-12 (PER-221). The builder runs it on every attempt;
see *Every PR says what undoing it would leave behind* below.

Without `--function` the container is a `test` host, so no service role is
deployed. `--function <f>` converges that function's role with its fleet
`group_vars/<f>.yml` and the rig's fake vault, through a throwaway copy of the
test inventory.

Destroy → create → converge → converge again requiring `changed=0` → destroy,
on success, failure or Ctrl-C. Run it as `builder` — the rig key lives in that
home. A PASS means **"this deploys"**, never "this works": the rig's vault is
fake, so nothing reaches Slack, healthchecks.io or Home Assistant
([TESTING_GOALS.md](TESTING_GOALS.md) goal 3).

What makes it possible, and what each piece does *not* grant:

| Piece | Grants | Does not grant |
|---|---|---|
| `~/.ssh/rig_runner_ed25519` | `create`/`destroy`/`start`/`stop`/`status` of CT 198/199 on cwwk; root on those two containers once created | a shell on cwwk, `pct`, any other VMID, any fleet host |
| Ansible in `/opt/ansible`, pinned to the laptop's version | running playbooks | anything to connect *with* beyond the rig key — there is no fleet key here |
| `tests/lib/no_vault_pass.sh` | loading the rig's plaintext vault | the fleet vault: it decrypts nothing, so a play that reaches for it fails closed |

`rig_ct create` installs this box's public key into the new container — baked
into `rig_ct` at deploy time, never passed in. Changing the key or the
provisioning script needs `provision_rig_access.yml` from the laptop.

---

## The unattended builder (PER-85 part 2)

Turns a Linear issue into a draft PR with a test result, with nobody in the
middle. Two kinds of issue feed it: **faults** the fleet found itself
(`agent/fleet`, filed by agent-lxc from a sweep or an alert) and **tasks**
Ignacio asked for (`builder`, filed by hand or through Claude). Design and what
was rejected: ARCHITECTURE_DECISIONS.md § Agent Access.

```
agent-lxc   :37 sweep -> :47 Tier 2 plan, stamped with its Build check -> :57 filer: agent/fleet issue + plan comment
workbench   :17 fleet-builder.timer (root): oldest ready Todo issue, agent/fleet or builder
              -> (a fault) newest plan not repo-change: wait; Build check not passed: hand back, no attempt
              -> attempt recorded -> as autobuilder: worktree builder/fleet-<n> from origin/main
              -> claude -p (Opus, high effort; file tools only, no MCP) -> diff limits -> unit tests
              -> (a fault) its new tests fail on main -> CI lint -> rig_loop.sh (main's copy, on this tree)
              -> rig_loop.sh --revert-check (reported in the PR, never failing)
              -> draft PR "fix(fleet#<n>): …"   or, after 2 failures / a decline / 2 kills,
                 draft PR "[hand-back] fleet#<n>: …" (an empty commit; reasons + last diff in the body)
              -> either way, a review request to Ignacio: that is what tells him
agent-lxc   :57 filer: comments that PR on the issue, once; and once more if the fix
                merged 6 h ago and the finding is still there
```

**Tasks: the `builder` label (2026-10-14).** Any Todo issue on team PER with
the `builder` label is ready at once: no plan, its **description is the spec**.
Comments are not read, so a comment can't change what gets built, and an
empty description waits. It is held to every limit below. The prompt says the
task cannot widen them, and asks for a decline (with what the task would need
to say) rather than a guess. Differences from a fault:

| | fault (`agent/fleet`) | task (`builder`) |
|---|---|---|
| ready when | the newest Tier 2 plan says repo-change and its Build check passed | at once, if the description is not empty |
| branch / title | `builder/fleet-<n>`, `fix(fleet#<n>): …` | `builder/per-<n>`, `<type>(PER-<n>): …`, type from a closed list |
| link to the issue | the filer's comment | Linear's own, from the title and branch |
| closes | the filer, once the finding is absent for a day and no builder PR for it is open; an open PR holds it in `In Review` | Linear, when Ignacio merges the PR |

`builder` is deliberately **not** an `agent/*` label: that group means
machine-owned and auto-closing, and a task stays Ignacio's. Merging is him
accepting it, which is why Done-on-merge is right here and wrong for a fault.
An issue carrying both labels is a fault. Each kind is read from its own
label, never inferred from the other's absence.

**No fault's PR carries a linkable Linear identifier.** Issue PER-120 becomes
`fleet#120` and branch `builder/fleet-120`, and the harness rewrites any
`PER-<n>` the model wrote as `PER <n>`. The PER team's Git automation moves
a linked issue to Done when its PR merges: PER-117 closed two seconds after
its merge, before the fix was deployed. An `agent/fleet` issue closes only
when the filer has seen the finding absent for a day. The filer's comment
carries the link from issue to PR.

**A merged fix that does not hold is a human's call.** The builder never
retries an issue it has finished. If the finding is still there 6 h after
the merge, the filer says so on the issue, once. Either the fix wasn't
deployed or it didn't work, and looping the builder on its own failed fix is
what shadow mode exists to prevent.

| Piece | Where | Owner / mode |
|---|---|---|
| poller, run script, isolation check | `/usr/local/lib/fleet-builder/` | root, 0755 |
| read-only Linear key, Claude token | `/etc/fleet-builder/` | root, 0600 |
| attempt state, daily count | `/var/lib/fleet-builder/issues/<PER-x>`, `daily/<UTC date>` | root, 0700 |
| job dirs (prompt, claude.json, unit.log, rig.log, diff, cost) | `/var/lib/fleet-builder-jobs/<PER-x>-<n>` | autobuilder |
| clone and worktrees | `/home/autobuilder/{repo,worktrees}` | autobuilder, 0700 |
| log | `/var/log/fleet_builder.log` | root |

**Why `autobuilder` and not `builder`.** The harness runs tests the model may
have edited, so that code runs with the account's reach. `builder` has the
claude.ai login, and on it `claude -p` loads Gmail, Drive, Calendar and Slack.
`autobuilder` has no login, no MCP servers, and is refused every path in the
table above that it does not own. `fleet-builder-isolation.timer` re-proves
that hourly at :30 and fails its unit — which the sweep reports — if any of
those becomes readable, **or missing**: a check that a missing file is
"unreadable" would pass forever.

**Limits** (`roles/services/workbench/defaults`, `builder_*`): 2 attempts per
issue, 2 attempts per UTC day, 100 changed lines outside `tests/` and 400 inside it
(counted apart since 2026-10-14: a test is the proof, and PER-131's 7-line fix
came with a 95-line test that the old single limit of 60 refused), no vault, CI (`.github/`,
`scripts/ci/`), inventory or `docs/local/` paths except a function's own
`ansible/inventory/group_vars/<function>.yml` (see below), $10 (an API-equivalent estimate, not a
charge) and 30 min per model run. Nothing merges: the machine account cannot push to `main`.

**What the builder may change in the inventory (2026-11-29).** Config faults
(thresholds, allowlists, grace windows) are fixed in per-function
`group_vars`, and PER-202's was one: with the whole inventory forbidden, that
class could only ever be handed back. Now `group_vars/<function>.yml` is
allowed. Still forbidden: `group_vars/all/` (the SSH key every host trusts for
the observer, and the backup encryption key), `agent.yml` (the observer's own
access), `workbench.yml` (the builder's own), any vault file, `hosts.yml` and
the rig's inventory. The rule is three regular expressions in
`group_vars/all/main.yml`, a file the builder cannot change, read by this
harness and by agent-lxc's Build check, which hands a plan back before an
attempt is spent on such a path.

**A unit failure names its suites, and says when main fails them too
(2026-12-06).** Both attempts at PER-220 (PR #59) came back as just "unit
tests failed". The cause was a suite main itself failed on Linux, and telling
that apart from a bad fix took a human on the workbench. Now the reason names
the failing suites from the runner's summary line. The harness also reruns
each of them on a clean worktree of main:

| outcome | reason |
|---|---|
| only the change fails them | `unit suites failed: a b` |
| main fails them too | `unit suites fail on main too, so main is broken; fix main first: a b` |
| both | `unit suites failed: a; also failing on main, so main is broken: b` |
| no summary line (the runner broke) | `unit tests failed`, as before |

A suite the attempt added is not on main, so its failure counts as the
change's. The reason is one line of at most 200 characters, cut at a word and
marked `...`. `failure.md` holds each failing suite's last 30 lines, stdout
and stderr. It reaches the next attempt and the hand-back PR. Like every
`failure.md`, it is redacted first: Slack webhook paths, `sk-ant-`, GitHub and
`xox?-` tokens become `[REDACTED]`. The repo is public. Nothing else changed:
the hand-back title, which the filer matches, still reads "no change passed
the unit tests and the rig".

**An attempt main broke is not counted.** When every failing suite fails on
main too, the poller records `held <epoch> <main sha>`: the attempt is
refunded, and the issue waits while main is still at that commit (read with an
anonymous `git ls-remote` of the public repo; if main cannot be read, it keeps
waiting). Once main moves, the issue is tried again. The daily cap is still
charged, since the model run was real. A refund needs the commit the run
tested (`base` in the job dir); without one, the attempt counts. If the change
also broke suites of its own, it counts as usual.

**Every PR asks Ignacio to review it (2026-11-29).** Until then no builder PR
requested anyone, and the repo was not watched, so GitHub told nobody a PR
existed: PR #45 sat 12 days. The harness now requests a review from
`builder_pr_reviewer` (the repo owner) on every PR it opens or reuses, fix or
hand-back, and checks GitHub's answer lists him; if not, the run fails and the
poller retries it, so an unannounced PR is never counted as finished.

**A fault's new tests must fail on main (2026-11-28).** Green tests prove a
change agrees with its own tests, not that the tests exercise the fault: PRs
#38, #40 and #51 passed everything and silenced their alert instead of fixing
it. After the unit tests pass, the harness checks out main as it was before
the attempt, copies in the attempt's `tests/` changes, and runs each
`tests/unit/*_test.sh` it added or changed. At least one must fail on an
assertion (a `✗` line, every unit test's `fail()` marker). Passing on main, or
crashing without a `✗`, fails the attempt with that log fed to attempt 2. The
PR lists which tests failed on main. Tasks are exempt: their spec is
Ignacio's, and a refactor's test may rightly pass on main. **The gap it
leaves:** a test that the check still alerts on the real failure passes on
main too, so nothing here proves the change did not just mute the check.
The Build spec's **Must keep** is where that case is named; the builder is
told to test it, and nothing yet checks that it did.

**A fault is built only from a Build spec that passed the check (2026-11-28).**
Until now any plan comment made a fault ready, so plans that said
`host-action`, or named a deployed path for the repo file, reached the builder
anyway. Tier 2's plan now carries a `## Build spec`: Root cause, Confidence
(of the Root cause only, since 2026-12-06), Disproof, Change (repo paths),
Must stop, Must keep, Out of scope, Needs a human.
`investigate.sh` checks it on agent-lxc, against the clone at the commit the
model read, and stamps one header line the model cannot write (any line it
writes under that name is deleted first):

| Build check | when | the poller |
|---|---|---|
| `passed` | every field filled; Confidence `high`; Needs a human `no`; each Change path is one the builder may change, and exists at that commit or is `(new)` in a directory that does; Deployed matches repo is not `no` | attempts it |
| `failed — <reasons>` | any of those fails, or there was no clone; each reason names its rule (`root cause confidence is medium`, `needs a human: decision — …`, `` `<path>` is a path the builder may not change ``) | hands it back at once with the reasons; no attempt is spent |
| `n/a (Action: …)` | the plan is not a repo change | waits: the plan comment tells a person what to do, and a later plan may say repo-change |

The check is made on agent-lxc because the clone is there and this box has no
copy root can trust (`autobuilder`'s clone is writable by the code it tests).
The poller reads only the verdict, from the newest plan. A spec can pass and
still be wrong: the builder's prompt makes the spec its job, and tells it to
decline, naming the field, when the code shows the spec is wrong.

**The rig converges the role a change touches (2026-11-30).** The builder maps
each changed path to its function (`ansible/roles/services/<role>/`, with plex,
samba and transmission as `media`; `group_vars/<function>.yml`;
`scripts/services/<function>/`) and runs `rig_loop.sh --function` once per
function listed in `builder_rig_functions` (`<function>:<deb12|deb13>`, the Pis
on Debian 12). A function not listed is named in the PR as **not exercised**,
and the base rig runs as before. The list holds only functions a probe run has
proven: one the rig cannot carry would fail every attempt that touches it.

**Every PR says what undoing it would leave behind (2026-12-12).** After the
rig passes, the harness reruns each function it converged as
`rig_loop.sh --function <f> --revert-check <base>`, with main as the attempt
started, and writes a `## Roll back` section after the deploy section: the
`bin/rollback <branch>` line, then per target *revert verified clean on the
rig*, the leave-behind list, or *revertibility not checked* and why. A 🔴 line
opens it when main does not converge again. Nothing in it fails the attempt: a
leave-behind can be a deliberate one-way change, and that is a review call
([ROLLBACK.md](ROLLBACK.md#3-flagging-it-before-the-merge) § 3). The checks
share one budget, `builder_revert_timeout_seconds`, which is added to
`TimeoutStartSec`.

**The rig that judges an attempt is main's (2026-12-12, PER-234).** The model
may edit `tests/`, so the harness never runs the worktree's rig. It exports
`tests/rig_loop.sh`, `tests/lib/rig_snapshot.sh` and `tests/lib/no_vault_pass.sh`
from the attempt's base commit into `<job>/judge`, and runs
`rig_loop.sh --tree <worktree>`, for the rig and the revert check. A missing or
malformed base fails the attempt as a rig error. A PR whose change edits one of
those files opens with "This change edits the rig that judges it": main's rig
judged it, and the edit was never run. A new file `rig_loop.sh` reads must be
added to `RIG_JUDGE_FILES` in `fleet_builder_run.sh.j2`, or every attempt's rig
fails, closed. **Deploy order:** main's `rig_loop.sh` must know `--tree` before
the run script reaches the workbench; both are in the same merge.

**Every PR ends with how to deploy it, and how to tell it worked (2026-12-02).**
The section is derived from the paths the change touches, never written by the
model, because a wrong `--tags` is a green run that deployed nothing:

| Path | Command |
|---|---|
| `ansible/roles/services/<role>/` | `services.yml --limit <its function's hosts> --tags <role>` |
| `group_vars/<function>.yml` | the same, for every role of that function (media: plex, samba, transmission) |
| `scripts/services/<dir>/<file>` | the roles that name the file, else those that name the directory |
| proxmox, opnsense (platform role or scripts) | `deploy_monitoring.yml --tags proxmox` or `--tags opnsense` |
| `scripts/common/` | `deploy_monitoring.yml` |
| `tests/`, `docs/`, `*.md` | nothing |

Anything else is listed as **no command derived**, to deploy by hand. The hosts
come from the inventory when the workbench is deployed (`builder_function_hosts`),
so they cannot drift from `hosts.yml`. `--tags media` would deploy nothing: that
tag is on services.yml's include, not on the plex, samba and transmission tasks.
The PR then says to run each command twice (`changed=0` the second time) and, for
a fault, that the fix holds once its incident key stops appearing; if it does
not, the 08:30 list moves the issue to *Your decision*. A fault's PR quotes its
Tier 2 plan, collapsed and fenced so host output renders as text. It is quoted,
not linked: a Linear URL carries `PER-<n>`, which would close the issue on merge.

**CI's lint runs before the rig (PER-159).** `scripts/ci/lint.sh` is the one
copy of CI's lint (ansible-lint, Jinja and playbook syntax, shellcheck on
`tests/`, role structure), and the workflow calls it too, so the builder and CI
cannot disagree about the command list. PR #23 is why: unit tests and the rig
both passed and CI's shellcheck still failed. `scripts/ci/` is a forbidden
path, so the lint an attempt is judged by is always main's. The tools come
from there too: `scripts/ci/install_lint_tools.sh` installs ansible-lint and
shellcheck at the newest versions public for 20+ days. CI runs it on every
job; here `lint-tools-refresh.timer` rebuilds `/opt/lint-tools` daily, so both
float to the same versions with nothing to bump, this box at most a day behind.
Debian's shellcheck 0.10 once failed the builder on a main CI had passed,
because it names a finding differently from 0.11; lint.sh now prints the
versions it ran with, so a disagreement explains itself. A failed refresh
leaves the unit failed (the agent-lxc sweep reports it) and the last build in
use. Refresh by hand: `sudo systemctl start lint-tools-refresh.service`.

**Watch and rotate the builder's Claude token (PER-235).** The builder's
`claude -p` runs on a `claude setup-token` credential, which asks for one year
(31536000 s). Nothing can tell when it ends: the CLI shows the end once, on
the screen that prints the token, and saves nothing; `claude auth status`
gives an end date only for a stored login; and the API sends none, not even to
the token's holder (Claude Code 2.1.332's source, and a live call, 2026-12-13).
So `check_claude_token.sh`, daily at 07:41, pages in #home-alerts on either
half:

- **Anthropic no longer accepts it.** `fleet-builder-token-probe.timer` runs
  at 07:31 as `autobuilder`, with the token from the same root-only file the
  poller hands over, and calls `GET /v1/models`, which runs no inference. It
  writes `ok`, `rejected <HTTP code> <the API's reason>`, `unreachable` or
  `missing` to `/var/lib/fleet-builder-token/probe`. This is what catches a
  token revoked, replaced or ended early, which no date can. A probe older
  than 26 h pages too.
- **It nears its end.** The issue date sits next to the token in
  `group_vars/workbench.yml` (`workbench_anthropic_token_issued`), and the
  check pages from 30 days before issue + 365 days.

When the token lapses, every attempt fails, and that looks like a builder
fault. Renewal cannot be automated: a setup-token is made only through the
browser sign-in, and `CLAUDE_CODE_OAUTH_REFRESH_TOKEN` is a one-time login
that becomes an ordinary ~30-day stored login. Rotating it, on the laptop:

1. `claude setup-token`, signed in as the account the builder bills to. Copy
   the token it prints.
2. `ansible-vault edit ansible/inventory/group_vars/all/vault.yml`, and replace
   `vault_anthropic_builder_token`.
3. Set `workbench_anthropic_token_issued` to today's date, in the same commit.
4. `ansible-playbook ansible/playbooks/services.yml --limit workbench-lxc --tags workbench`.
   This writes both env files (`/etc/fleet-builder/claude.env`,
   `/etc/claude-remote-control.env`) and the check. The second file's handler
   restarts Remote Control, so a phone session drops for a moment.
5. `sudo systemctl start fleet-builder-token-probe` to probe the new token
   now. The check's next run logs `ends in 365 days; Anthropic accepted it`,
   and the page clears with a recovery in #home-logging.
6. Revoke the old token at `https://claude.ai/settings/claude-code`, the
   address `claude setup-token` prints under the token.

**Operating it** (as `choco`, with sudo):

```sh
sudo systemctl start fleet-builder.service       # one poll now
sudo systemctl kill fleet-builder.service        # abort; the attempt is already counted
sudo cat /var/lib/fleet-builder/issues/PER-123   # attempt history, final outcome
sudo tail -50 /var/log/fleet_builder.log
sudo rm /var/lib/fleet-builder/issues/PER-123    # let the builder try an issue afresh
```

**The one number:** share of builder PRs merged without edits, and cost per
merged PR. Both come from GitHub alone: a PR merged with only commits authored
by `ignaciojimenez-builder`, and the `builder-cost-usd:` line in its body.

## Deliberate absences

None of these are toggles to flip. They are the reason the box exists as a
separate thing:

- **No `read_agent` private key.** `primary_function: workbench` keeps it out
  of `group_vars/agent.yml`, the only place fleet access lives. Verified: SSH
  to `cwwk` is refused on an **open** port — the path exists, the credential
  does not.
- **No Ansible vault password.** It never leaves the laptop's Keychain.
- **No `pct`, and exactly one hypervisor right.** `rig_runner@cwwk` accepts
  five verbs against CT 198/199 through a forced command and nothing else — no
  shell, no `pct`, no argument the caller can pass ([PER-67](https://linear.app/lacopadeeuropa/issue/PER-67),
  `roles/rig_access`). It is a guest that may recycle two disposable
  containers, not an operator. See [The test loop](#the-test-loop).
- **No Secure-Enclave signing key.** Signed merges stay on the laptop, so
  nothing this box produces carries a human attestation.
- **No push to `main`.** Git and `gh` here authenticate as the machine account
  `ignaciojimenez-builder`. It has a classic PAT scoped to `public_repo` only,
  and is a collaborator with the write role. `main`'s ruleset admits only the
  admin role, so this box can push branches and open PRs, but cannot push,
  force-push or merge to `main` (forced 2026-10-11, PER-107). A repo the
  builder has not been invited to is read-only from here; invite it
  deliberately, per repo.

`system/agent_access.yml` *does* run here — it runs on `hosts: all`. That is
intended and is not a hole: it templates an `authorized_keys` file and ships no
private key, so it gives `agent-lxc` a way **in** rather than giving this box a
way **out**.

🔴 The one change that would quietly undo all of it is giving this host
`primary_function: agent`, or adding it to a group that loads `agent.yml`.
Do not.
