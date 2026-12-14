# What the test environment is for

**Four goals. Three were the reason the disposable container was built; the
fourth is what actually got built first.** Written 2026-08-18, after a green,
well-tested rig turned out not to be the thing that had been asked for.

📌 **Why this file exists.** None of these goals were written down. So nothing
ever contradicted anything, drift was invisible, and the gap only surfaced when
Ignacio blocked a merge and asked. **A goal that is not written down cannot be
missed — it can only be forgotten.** Add to this file before building, not after.

> Companion docs: [TEST_CONTAINER.md](TEST_CONTAINER.md) is *how* to create and
> destroy the containers. [`tests/README.md`](../tests/README.md) is *how* to run
> the suite. This file is *why any of it exists*, and is the one to read first.

---

## Goal 1 — Run real playbooks against a host that is created and destroyed

**So that** any agent or human asked to change something for a Debian host can
prove the change converges before it reaches a fleet host, and **so that**
`bootstrap.yml` — the one playbook that by definition cannot be tested on an
already-bootstrapped host — is testable at all.

**Status: built, from a bare host through to `changed=0`.** One gap remains
(CI, below), and it does not block proving a change. What exists was nearly lost to a
documentation error (see TEST_CONTAINER.md).

| Built | |
|---|---|
| Create **and destroy** | `tests/provision_test_container.sh` (`--destroy`), idempotent; refuses to destroy anything not named like a test container |
| A real test inventory, with its own vault | `ansible/inventory_test/hosts.yml` — connects **as the infrastructure user over sudo**, not root, so every `become` path is genuinely exercised; `is_test_environment: true`; dead Slack tokens so a rig can never page a real channel; overrides at host level with the precedence reasoning recorded |
| Two OS targets | CT 199 (Debian 13 — twin of the LXCs) and CT 198 (Debian 12 — proxy for the four Pis). Chosen on **OS release, not CPU**: that is where a POSIX shell script actually trips |
| The bootstrap path | `TEST_CT_BARE=1` leaves the container with root and nothing else, the only state in which bootstrap's user-creation branch runs |

| Missing | |
|---|---|
| ~~`bootstrap.yml` and a full `site.yml` have never been run against a container~~ | ✅ **Done 2026-09-21.** Both converge against CT 199, and a second `site.yml` run reports `changed=0` — see goal 3's re-decision for the numbers. Doing it found the reason it had to be done: four SSH tasks reported `changed` forever, because `bootstrap.yml` forced `PermitRootLogin no` while the canonical template sets `prohibit-password` on a test host. The rig could never have reported "converged". |
| ~~No one-command loop~~ | ✅ **Done 2026-10-03, and it runs on the workbench.** `tests/rig_loop.sh`: destroy → create → converge → `changed=0` on a second converge → destroy, always. Driven over the `rig_ct` grant, converging through `inventory_test/` only, with no fleet key and no vault password on the box. See [WORKBENCH.md](WORKBENCH.md#the-test-loop). |
| ~~The bare/root bootstrap path had never run~~ | ✅ **Done 2026-10-04.** On a `TEST_CT_BARE=1` container it could not bootstrap at all: a refused login is UNREACHABLE, so detection never reached `root`. Fixed and proven from bare to `changed=0` ([archive/DONE.md](archive/DONE.md#2026-10-04--bootstrap-could-not-bootstrap-a-fresh-host-its-first-run-on-a-bare-container-todo-3a-per-67)). |
| ~~A service role was never deployed before its PR~~ | **Built 2026-11-30, enabled per function.** `rig_loop.sh --function <f>` converges a function's role with its fleet group_vars; the builder runs it for each function a change touches that `builder_rig_functions` lists, and names the rest as not exercised in the PR. The list fills from probe runs, one function at a time: `workbench` and `audio_playback` passed on 2026-12-01; `audio_streaming`, `homeassistant`, `media` and `agent` on 2026-12-05 (PER-204). |
| Not in CI | `.github/workflows/` runs lint and the unit suites (in a Debian 13 container), not the rig: it needs the Proxmox test containers |
| ~~No `--create` in the sandbox~~ | ✅ **Done 2026-10-11.** `tests/sandbox.sh --create` recreates CT 199/198 from the workbench over the `rig_ct` grant, with no tap. A *bare* container is still a laptop job, by design. |

### Goal 1a — Prove a revert returns a host to main

**So that** the cost of undoing a change is known before it merges, not worked
out under pressure after it breaks a host. A revert takes a task out of the
playbook; it does not take its effect off the host, and converging main again
never removes what main has stopped mentioning
([ROLLBACK.md](ROLLBACK.md#what-a-revert-does-not-undo)).

**Status: built 2026-12-06, proven live 2026-12-12 (PER-221).** `rig_loop.sh
--revert-check <base>` converges `<base>`, then the change, then `<base>` again
on one fresh container, and prints what the change left that the second
converge did not remove. Unit-tested with stubs
(`tests/unit/rig_revert_check_test.sh`). The live acceptance,
`tests/revert_check_acceptance.sh` on CT 199, passed all three cases. The
planted change left exactly its cron entry and its file behind; the control and
the tombstones left nothing. No list had an extra entry, so a real converge
makes no snapshot noise.

| Missing | |
|---|---|
| The builder runs it, live | wired 2026-12-12 (the PR's `## Roll back` section, ROLLBACK.md § 3) and unit-tested, but no real builder attempt has run it yet |
| Mode, ownership, data | the snapshot hashes content only, under `/etc`, `/usr/local`, `/opt` and `scripts_dir`; see `tests/lib/rig_snapshot.sh` for every blind spot |

## Goal 2 — A quick throwaway host to try something on

**So that** "I want to poke at this" never means poking at `dockassist`.

**Status: done.** `tests/sandbox.sh` — `--shell`, `--root`, `--deb12`, `--push`
(working tree, uncommitted included, no Ansible and no vault), `--run`,
`--reset`, `--status`, and since 2026-10-11 `--create`: a fresh container from the
workbench with no tap.

## Goal 3 — agent-lxc tests its own proposed fixes end to end

**So that** the fleet observer can go from *"here is a plan"* to *"here is a
change I ran against an ephemeral copy and watched work"*.

**Status: 0%, and blocked on four independent axes — every one of them a
deliberate safety decision, not an oversight.**

| Blocker | Where |
|---|---|
| `read_agent` may run `pct list`/`status`/`config` and **nothing else** — no `create`, `destroy` or `exec` | `roles/agent_access/templates/sudoers_debian.j2` |
| The model's only tool is `Bash`, allowed `ssh *-agent *` and little else (`claude_settings.json.j2`) | agent role config; `docs/AGENT_LXC.md` — *"The agent never writes to any host; that is structural."* |
| **The vault password is macOS Keychain.** `bin/vault_pass.sh` is `security find-generic-password`, a command that does not exist on Linux — so no vault-touching playbook can run on agent-lxc at all | `bin/vault_pass.sh` |
| No repo clone on the container | — |

### ✅ DECIDED 2026-08-18 — option (a): the agent proposes, a human runs

**The agent writes the change and the test; a human triggers the ephemeral run.**
No new grants: no `pct create/destroy/exec`, no Linux-reachable vault.

**Because** the two halves of full autonomy have very different prices. Scoped
`pct` on the 198/199 range is a narrow, arguably reasonable grant. **A
Linux-reachable vault path is not** — it moves the fleet's secrets from "behind
a Touch ID prompt on one laptop" to "readable by a long-running network service
that executes model output". That is the exposure, and it buys only the removal
of a human tap.

**Reassess when** goal 1's one-command loop exists and has been used enough to
know whether the tap is actually the bottleneck. Until then the tap is cheap and
the blast radius is the point.

🛑 **Do not quietly widen this.** Adding `pct exec` "just to check something", or
committing a vault password to make a playbook run on the container, re-opens
this decision without anyone deciding it. If the tap becomes the bottleneck, say
so and re-decide in this file.

### ✅ RE-DECIDED 2026-09-21 — the tap was the bottleneck

**Superseded by evidence, in the manner the paragraph above asks for.** The tap
became the bottleneck the moment the goal became a closed loop: agent-lxc
diagnoses, a builder box writes the fix, and the fix is validated without a
human in the middle. A per-run Touch ID tap breaks that loop by design.

**The refusal held on one specific ground** — *"a Linux-reachable vault path
moves the fleet's secrets from 'behind a Touch ID prompt on one laptop' to
'readable by a long-running network service that executes model output'."*
That ground is now removed rather than overruled, because **the rig never
needed the fleet's secrets at all.**

Measured 2026-09-21 against CT 199, with a plaintext vault containing nothing
real:

| Run | Result |
|---|---|
| `bootstrap.yml` — the playbook this goal most exists for, never before run against a container | ok=23, changed=11, **failed=0** |
| `site.yml` — full convergence | ok=104, changed=29, **failed=0** |

Exactly **one** vaulted variable was load-bearing, and it is not a credential:
`vault_infrastructure_user`, the account name. Everything else — Slack tokens,
healthcheck URLs, API keys — took fake values without complaint. What landed on
the container was verified rather than assumed: its cron carries
`TEST/TEST/testcontainernotarealwebhook` and no real healthcheck UUID, so the
rig cannot page a real channel.

**Granted, therefore:** scoped `pct create`/`destroy`/`exec` on the **198/199
range only** — the half this file already called *"narrow, arguably
reasonable"* — plus a **test-only vault holding nothing real**. The expensive
half stays refused: no real vault on any always-on Linux box, and fleet writes
and signed merges stay laptop-gated.

**What this still does not buy — and the reason to keep reading before trusting
a green run.** A fake vault proves *deployment* correctness: the playbook
converges, templates render, files, modes and crons land. It cannot prove
*integration* correctness: that what was deployed actually reaches Slack,
healthchecks.io, Home Assistant or the OPNsense API. A check wired to a dead
webhook can still report success, which is the failure mode goal 4 exists to
catch. **Treat a green rig run as "this deploys", never as "this works".**

🛑 The same rule still applies to what remains: if the real vault is ever wanted
on the builder, re-decide it here, with the reason.

📎 Enabled by resolving `vault.yml` from `inventory_dir` rather than
`playbook_dir`, so an inventory can carry its own vault.

✅ **Landed 2026-09-28.** The rig lives at `ansible/inventory_test/` with
`group_vars/all/vault.yml` holding nothing real, and converges CT 199 to
`changed=0` with no fleet secret anywhere on the control machine. Doing it
found that the rig had never executed a checked script at all — the dead
webhook tokens were the wrong *shape* and the wrapper rejected them before
running anything (item 43, now in archive/DONE.md).


## Goal 4 — Regression-test the monitoring scripts (the unplanned one)

**So that** a check cannot silently lose the ability to fail. This is what
`tests/run_tests.sh` and `tests/cases/` are, and it is the only goal with a
finished, green implementation.

It was not on the original list, and it earned its place: it exists because
`system_health_check.sh` printed a red ❌ and exited `0` on all seven hosts for
its entire life. **Printing an error and reporting one are different things**,
and only forcing the condition tells them apart.

**Status: done and green** — 10/10 on CT 199, cases arrange as root and exercise
as the unprivileged user. See [`tests/README.md`](../tests/README.md).

---

## The rule this file encodes

**A test rig is only as good as the question it answers, and the question has to
be written down.** Goal 4 was built well and reviewed carefully; nobody noticed
it was answering a different question from the one that motivated the container,
because the motivating questions lived only in Ignacio's head.

So: **before building test infrastructure, add the goal here.** If the work in
front of you does not map to a goal in this file, that is the finding — say so
before writing the code.
