#!/bin/sh
# shellcheck disable=SC2016  # backticks in the expected lines are Markdown, not command substitution
# bin/rollback <branch>: a local revert branch for a merged PR, and the steps
# that follow it (docs/ROLLBACK.md § 2).
#
#   tests/unit/bin_rollback_test.sh
#   SH=dash tests/unit/bin_rollback_test.sh
#
# The git side is real: a bare "origin" and a caller's clone, with --no-ff
# merges titled the way main's are. Only `gh` is a stub, returning a JSON
# fixture per branch. The test's git config turns commit signing on with a gpg
# that logs and fails, so a revert that tried to sign would show up.
#
# What it pins:
#   - the happy path: revert/<branch> is one commit on the fetched origin/main
#     that undoes exactly the merge; the git ms line, the deploy block verbatim
#     and the leave-behind list are printed; nothing in a fenced block is
#     mistaken for a section
#   - every refusal creates no branch: PR not merged, no matching merge, two
#     matching merges, already reverted, branch exists, gh failing
#   - a conflicting revert creates no branch and leaves no worktree behind
#   - the caller's checkout (HEAD, local main, a dirty file) is never touched,
#     and nothing is pushed or signed
#   - a body with no Roll back section says so instead of printing nothing

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SH=${SH:-sh}
# Overridable so a mutated copy can be run against the same cases.
ROLLBACK=${ROLLBACK_BIN:-$REPO_ROOT/bin/rollback}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

# ── An isolated git: no user config, signing on and booby-trapped ─────────
GIT_CONFIG_GLOBAL="$WORK/gitconfig"
GIT_CONFIG_NOSYSTEM=1
export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
mkdir -p "$WORK/bin"
cat > "$WORK/bin/fake-gpg" <<EOF
#!/bin/sh
echo "gpg \$*" >> "$WORK/gpg.log"
exit 1
EOF
chmod +x "$WORK/bin/fake-gpg"
cat > "$GIT_CONFIG_GLOBAL" <<EOF
[user]
    name = Tester
    email = tester@example.invalid
[init]
    defaultBranch = main
[commit]
    gpgsign = true
[gpg]
    program = $WORK/bin/fake-gpg
[advice]
    detachedHead = false
EOF

# The fixture history itself is built unsigned.
g() { git -c commit.gpgsign=false "$@"; }
SEED="$WORK/seed"
g init -q "$SEED"
cd "$SEED" || exit 1
printf 'a\nb\nc\n' > app.conf
printf 'line1\n' > conflict.txt
printf 'readme\n' > README
g add . && g commit -qm 'initial'

# feature <name> <file> <content> — a branch builder/<name> off main with one
# commit; prints its head
feature() {
    g switch -q -c "builder/$1" main
    printf '%s\n' "$3" > "$2"
    g add "$2" && g commit -qm "change $1"
    g rev-parse HEAD
    g switch -q main
}
merge() { g merge -q --no-ff -m "Merge builder/$1: $1 (PR #$2)" "builder/$1"; }

H3=$(feature fleet-3 conflict.txt fleet3); merge fleet-3 3
printf 'later\n' > conflict.txt; g commit -qam 'main moves the line fleet-3 changed'

H4=$(feature fleet-4 f4.txt four); merge fleet-4 4
M4=$(g rev-parse HEAD)
g switch -q -c revert/builder/fleet-4 main
g revert -m 1 --no-edit "$M4" >/dev/null
g switch -q main
g merge -q --no-ff -m 'Merge revert/builder/fleet-4: revert PR #4' revert/builder/fleet-4

H5=$(feature fleet-5 f5.txt five); merge fleet-5 5
M5b=$(g commit-tree "HEAD^{tree}" -p HEAD -p "$H5" -m 'Merge builder/fleet-5: again (PR #5)')
g update-ref refs/heads/main "$M5b"
g reset -q --hard main

H6=$(feature fleet-6 f6.txt six); merge fleet-6 6
H8=$(feature fleet-8 f8.txt eight); merge fleet-8 8
H7=$(feature fleet-7 f7.txt seven)   # never merged: squash-merged on GitHub
H2=$(feature fleet-2 f2.txt two)     # PR still open
H9=$(feature fleet-9 f9.txt nine); merge fleet-9 9
H10=$(feature fleet-10 f10.txt ten); merge fleet-10 10

g init -q --bare "$WORK/origin.git"
g push -q "$WORK/origin.git" main

# The caller clones now; fleet-1 merges after, so only a fetch can find it.
g clone -q "$WORK/origin.git" "$WORK/caller"
g switch -q -c builder/fleet-1 main
printf 'a\nB\nc\n' > app.conf
printf 'plant\n' > new-plant.conf
g add . && g commit -qm 'change fleet-1'
H1=$(g rev-parse HEAD)
g switch -q main
merge fleet-1 1
M1=$(g rev-parse HEAD)
g push -q "$WORK/origin.git" main
cd "$WORK" || exit 1

# The caller's checkout: on main, behind origin, with uncommitted work.
CALLER="$WORK/caller"
printf 'dirty\n' >> "$CALLER/README"
printf 'untracked\n' > "$CALLER/scratch.txt"
g -C "$CALLER" branch -q revert/builder/fleet-8 main
caller_state() {
    printf '%s %s\n' "$(g -C "$CALLER" rev-parse HEAD)" "$(g -C "$CALLER" symbolic-ref HEAD)"
    g -C "$CALLER" rev-parse refs/heads/main
    g -C "$CALLER" status --porcelain
    cat "$CALLER/README"
}
caller_state > "$WORK/caller.before"

# ── PR bodies and the gh stub ─────────────────────────────────────────────
mkdir -p "$WORK/fixtures"
cat > "$WORK/body_full.md" <<'EOF'
For the agent/fleet issue fleet#1 in Linear.

<details><summary>The Tier 2 plan this was built from</summary>

```text
## Deploy, then check
ansible-playbook FENCED-WRONG-COMMAND
## Roll back
Revert leaves behind:
- fenced-fake-item
```

</details>

## Verification

- Unit tests: `✅ 64/64 unit suites passed`

## Deploy, then check

From the laptop, after merging:

```sh
# cobra only
ansible-playbook ansible/playbooks/services.yml --limit cobra --tags plex
```

Run each command twice: the second run must report `changed=0` for every host.

The fix holds when `cobra.plex` stops appearing.

## Roll back

🔴 **Main did not converge again after this change** on the rig (`audio_streaming`, deb12): failed=1. Reverting this change may not bring a host back to main by itself: work out the rollback before merging.

If this change breaks a host once it is deployed, from the laptop:

```sh
bin/rollback builder/fleet-1
```

That makes the revert on a local branch and prints the signed merge to run, then the commands under *Deploy, then check*, to run again.

- `media` (deb12): the revert leaves 2 thing(s) behind, listed below.
- `audio_streaming` (deb12): main did not converge again after the change (🔴 above).

Revert leaves behind:

- media: `added cron choco: rig-revert-plant`
- media: `added file /etc/rig-revert-plant.conf`

Each of these stays on a host after a revert. Give it a `state: absent` task in the revert, or accept it as one-way (docs/ROLLBACK.md, "What a revert does not undo").

---
builder-cost-usd: 0.43
builder-attempt: 1
EOF
# Verified clean: a Roll back section with no list, so no tombstone note.
sed '/^🔴/,$d' "$WORK/body_full.md" > "$WORK/body_clean.md"
cat >> "$WORK/body_clean.md" <<'EOF'
If this change breaks a host once it is deployed, from the laptop:

```sh
bin/rollback builder/fleet-10
```

That makes the revert on a local branch and prints the signed merge to run, then the commands under *Deploy, then check*, to run again.

- `media` (deb12): revert verified clean on the rig. Main converged again with `failed=0`, and all 3 snapshot records the change made were undone.

---
builder-cost-usd: 0.20
EOF
cat > "$WORK/body_noroll.md" <<'EOF'
A hand-written PR.

## Deploy, then check

From the laptop, after merging:

```sh
ansible-playbook ansible/playbooks/deploy_monitoring.yml
```

Run each command twice: the second run must report `changed=0` for every host.

---
builder-cost-usd: 0.10
EOF

# fixture <branch> <state> <number> <head> <body-file>
fixture() {
    python3 -I - "$1" "$2" "$3" "$4" "$5" "$WORK/fixtures" <<'EOF'
import json, sys
branch, state, number, head, body, out = sys.argv[1:]
with open(body) as f:
    b = f.read()
pr = {"state": state, "number": int(number), "headRefOid": head, "headRefName": branch,
      "mergeCommit": {"oid": "0" * 40} if state == "MERGED" else None,
      "url": f"https://github.com/example/repo/pull/{number}", "body": b}
with open(f"{out}/{branch.replace('/', '_')}.json", "w") as f:
    json.dump(pr, f)
EOF
}
fixture builder/fleet-1 MERGED 1 "$H1" "$WORK/body_full.md"
fixture builder/fleet-2 OPEN 2 "$H2" "$WORK/body_full.md"
fixture builder/fleet-3 MERGED 3 "$H3" "$WORK/body_full.md"
fixture builder/fleet-4 MERGED 4 "$H4" "$WORK/body_full.md"
fixture builder/fleet-5 MERGED 5 "$H5" "$WORK/body_full.md"
fixture builder/fleet-6 MERGED 6 "$H6" "$WORK/body_noroll.md"
fixture builder/fleet-7 MERGED 7 "$H7" "$WORK/body_full.md"
fixture builder/fleet-8 MERGED 8 "$H8" "$WORK/body_full.md"
fixture builder/fleet-9 MERGED 9 "$H9" "$WORK/body_full.md"
fixture builder/fleet-10 MERGED 10 "$H10" "$WORK/body_clean.md"

cat > "$WORK/bin/gh" <<EOF
#!/bin/sh
echo "gh \$*" >> "$WORK/gh.log"
[ "\${GH_FAIL:-}" = 1 ] && { echo 'HTTP 401: Bad credentials (https://api.github.com/graphql)' >&2; exit 1; }
# gh pr view <branch> …
f="$WORK/fixtures/\$(printf '%s' "\$3" | tr / _).json"
[ "\$1 \$2" = "pr view" ] && [ -f "\$f" ] || { echo "no pull requests found for branch \"\$3\"" >&2; exit 1; }
cat "\$f"
EOF
chmod +x "$WORK/bin/gh"

# run <branch> [env…] — sets $out, $rc
run() {
    _b=$1; shift
    : > "$WORK/gh.log"
    out=$(cd "$CALLER" && env PATH="$WORK/bin:$PATH" "$@" "$SH" "$ROLLBACK" "$_b" 2>&1)
    rc=$?
}
has() { printf '%s\n' "$out" | grep -qF -- "$1"; }
hasx() { printf '%s\n' "$out" | grep -qxF -- "$1"; }
show() { printf '%s\n' "$out" | sed 's/^/      | /'; }
branch_exists() { g -C "$CALLER" show-ref --verify --quiet "refs/heads/revert/$1"; }
worktrees() { g -C "$CALLER" worktree list --porcelain | grep -c '^worktree '; }

printf '\n── bin/rollback\n'

# ── The happy path ────────────────────────────────────────────────────────
run builder/fleet-1
R=revert/builder/fleet-1
ORIGIN_MAIN=$(g -C "$CALLER" rev-parse origin/main 2>/dev/null)
_rparent=$(g -C "$CALLER" rev-parse -q --verify "$R^" 2>/dev/null)
if [ "$rc" -eq 0 ] && branch_exists builder/fleet-1; then
    pass "a merged PR: exit 0, $R created"
else fail "happy path (rc=$rc)"; show; fi

if [ "$ORIGIN_MAIN" = "$M1" ] &&
    [ "$_rparent" = "$M1" ] &&
    [ "$(g -C "$CALLER" rev-list --count "$M1..$R")" = 1 ] &&
    [ "$(g -C "$CALLER" rev-list --parents -n1 "$R" | wc -w | tr -d ' ')" = 2 ] &&
    g -C "$CALLER" diff --quiet "$M1^1" "$R" &&
    g -C "$CALLER" log -1 --format=%B "$R" | grep -q "This reverts commit $M1"; then
    pass "the branch is one commit on the fetched origin/main, and its tree is main before the merge"
else fail "revert commit wrong (origin/main=$ORIGIN_MAIN, M1=$M1)"; g -C "$CALLER" log --oneline -3 "$R" 2>&1 | sed 's/^/      | /'; fi

if branch_exists builder/fleet-1 && ! g -C "$CALLER" cat-file commit "$R" | grep -q '^gpgsig' && [ ! -s "$WORK/gpg.log" ]; then
    pass "the revert commit is not signed, and gpg was never called"
else fail "something was signed: $(cat "$WORK/gpg.log" 2>/dev/null)"; fi

if branch_exists builder/fleet-1 && [ -z "$(g -C "$WORK/origin.git" for-each-ref refs/heads/revert)" ] &&
    [ "$(g -C "$WORK/origin.git" rev-parse main)" = "$M1" ]; then
    pass "nothing was pushed"
else fail "origin changed: $(g -C "$WORK/origin.git" for-each-ref)"; fi

if grep -qxF "gh pr view builder/fleet-1 -R ignaciojimenez/infrastructure-automation --json state,number,headRefOid,body" "$WORK/gh.log"; then
    pass "gh reads the PR by branch from the repo"
else fail "gh call: $(cat "$WORK/gh.log")"; fi

if hasx "git ms $R" &&
    hasx '## Deploy, then check' &&
    hasx '# cobra only' && hasx 'ansible-playbook ansible/playbooks/services.yml --limit cobra --tags plex' &&
    hasx 'Run each command twice: the second run must report `changed=0` for every host.' &&
    hasx 'The fix holds when `cobra.plex` stops appearing.' &&
    ! has 'FENCED-WRONG-COMMAND' && ! has 'builder-cost-usd' && ! has 'Unit tests:'; then
    pass "prints the git ms line and the deploy block verbatim, and only that block"
else fail "git ms line or deploy block"; show; fi

if hasx '- media: `added cron choco: rig-revert-plant`' && hasx '- media: `added file /etc/rig-revert-plant.conf`' &&
    has "tombstone on $R for each item" && ! has 'fenced-fake-item'; then
    pass "prints the leave-behind list with the tombstone note, not the fenced fake"
else fail "leave-behind list"; show; fi

if has '🔴 **Main did not converge again after this change**' &&
    hasx '- `media` (deb12): the revert leaves 2 thing(s) behind, listed below.' &&
    has 'Give it a `state: absent` task in the revert' &&
    ! has 'If this change breaks a host' && ! has 'That makes the revert on a local branch' &&
    ! hasx 'bin/rollback builder/fleet-1' &&
    [ "$(printf '%s\n' "$out" | grep -cxF '```sh')" = 1 ]; then
    pass "prints the rest of the Roll back section, without its own bin/rollback paragraphs"
else fail "Roll back section"; show; fi

# Order matters on a phone: tombstones before git ms, git ms before the deploy.
_lb=$(printf '%s\n' "$out" | grep -nF 'rig-revert-plant`' | head -1 | cut -d: -f1)
_ms=$(printf '%s\n' "$out" | grep -nxF "git ms $R" | cut -d: -f1)
_dp=$(printf '%s\n' "$out" | grep -nxF '## Deploy, then check' | cut -d: -f1)
if [ -n "$_lb" ] && [ -n "$_ms" ] && [ -n "$_dp" ] && [ "$_lb" -lt "$_ms" ] && [ "$_ms" -lt "$_dp" ]; then
    pass "in the order they are done: leave-behinds, git ms, deploy"
else fail "order: leave-behind line $_lb, git ms $_ms, deploy $_dp"; fi

if branch_exists builder/fleet-1 && [ "$(worktrees)" = 1 ]; then pass "no temporary worktree left"
else fail "worktrees left: $(g -C "$CALLER" worktree list)"; fi

# ── Refusals: each one exits non-zero, says why, and creates no branch ────
# refuse <name> <branch> <message> [env…]
refuse() {
    _n=$1; _br=$2; _msg=$3; shift 3
    run "$_br" "$@"
    if [ "$rc" -ne 0 ] && has "$_msg" && ! branch_exists "$_br" && [ "$(worktrees)" = 1 ]; then
        pass "$_n: refused (\"$_msg\")"
    else fail "$_n (rc=$rc), expected \"$_msg\""; show; fi
}
refuse "PR not merged" builder/fleet-2 'is OPEN, not merged'
refuse "no matching merge" builder/fleet-7 'no merge on origin/main'
refuse "two matching merges" builder/fleet-5 '2 merges on origin/main'
refuse "already reverted" builder/fleet-4 'already reverted'
refuse "gh failing" builder/fleet-9 'Bad credentials' GH_FAIL=1
refuse "conflicting revert" builder/fleet-3 'conflicts'
if has 'conflicts' && [ -z "$(g -C "$CALLER" for-each-ref refs/heads/revert/builder/fleet-3)" ] &&
    [ -z "$(find "$CALLER/.git/worktrees" -mindepth 1 2>/dev/null)" ]; then
    pass "conflicting revert: no branch, no worktree metadata left"
else fail "conflict left something: $(ls "$CALLER/.git/worktrees" 2>&1)"; fi

_before=$(g -C "$CALLER" rev-parse revert/builder/fleet-8)
run builder/fleet-8
if [ "$rc" -ne 0 ] && has 'already exists' && [ ! -s "$WORK/gh.log" ] &&
    [ "$(g -C "$CALLER" rev-parse revert/builder/fleet-8)" = "$_before" ]; then
    pass "branch already exists: refused before gh is asked, and the branch is unchanged"
else fail "existing branch (rc=$rc)"; show; fi

# ── A Roll back section with nothing left behind ──────────────────────────
run builder/fleet-10
if [ "$rc" -eq 0 ] && branch_exists builder/fleet-10 &&
    hasx '- `media` (deb12): revert verified clean on the rig. Main converged again with `failed=0`, and all 3 snapshot records the change made were undone.' &&
    ! has 'for each item' && ! has 'no Roll back section' && ! has 'bin/rollback builder/fleet-10'; then
    pass "verified clean: the outcome line, and no tombstone note"
else fail "verified clean (rc=$rc)"; show; fi

# ── A body with no Roll back section ──────────────────────────────────────
run builder/fleet-6
if [ "$rc" -eq 0 ] && branch_exists builder/fleet-6 &&
    has 'no Roll back section' && ! has 'for each item' &&
    hasx 'ansible-playbook ansible/playbooks/deploy_monitoring.yml' && hasx "git ms revert/builder/fleet-6"; then
    pass "no Roll back section: the branch is made, and the output says nothing was checked"
else fail "no Roll back section (rc=$rc)"; show; fi

# ── Usage ─────────────────────────────────────────────────────────────────
out=$(cd "$CALLER" && "$SH" "$ROLLBACK" --help 2>&1); rc=$?
if [ "$rc" -eq 0 ] && [ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" = 1 ] && has 'usage: bin/rollback <branch>'; then
    pass "--help: one usage line"
else fail "--help (rc=$rc)"; show; fi
out=$(cd "$CALLER" && "$SH" "$ROLLBACK" 2>&1); rc=$?
if [ "$rc" -eq 2 ] && has 'usage:'; then pass "no argument: usage, exit 2"
else fail "no argument (rc=$rc)"; show; fi

# ── The caller's checkout, after everything above ─────────────────────────
caller_state > "$WORK/caller.after"
if branch_exists builder/fleet-1 && cmp -s "$WORK/caller.before" "$WORK/caller.after"; then
    pass "the caller's HEAD, local main and uncommitted work are untouched"
else fail "the caller's checkout changed"; diff "$WORK/caller.before" "$WORK/caller.after" | sed 's/^/      | /'; fi

printf '\n'
[ "$failures" -eq 0 ] && { printf 'all passed\n'; exit 0; }
printf '%s failed\n' "$failures"
exit 1
