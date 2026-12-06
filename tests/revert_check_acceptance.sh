#!/bin/sh
# Live acceptance for `rig_loop.sh --revert-check` (docs/ROLLBACK.md § 5).
# Runs ON THE WORKBENCH, as builder, from a clone that has the revert check.
#
#   tests/revert_check_acceptance.sh [<log-dir>]
#
# Builds four throwaway commits in a temporary worktree, never on a branch,
# and runs the revert check three times on fresh CT 199 containers (base rig,
# site.yml). Each fixture is one play appended to site.yml, limited to testlxc:
#
#   base        a unit, rig-revert-probe.service, running /bin/sleep, that
#               the play restarts whenever its file changes
#   planted     base, with the unit pointed at /bin/false, plus a cron entry
#               under a new name and a file at a new path
#   control     base, with only the unit pointed at /bin/false
#   tombstones  base, plus `state: absent` for the cron entry and the file
#
# Expected, as ROLLBACK.md § 5 words it:
#   planted  vs base        PASS; leave-behind is exactly the cron entry and
#                           the file; the change's footprint shows the unit
#                           failed; the unit is active after the revert
#   control  vs base        PASS; nothing left behind
#   planted  vs tombstones  PASS; nothing left behind
# Anything more in a list is snapshot noise, to fix before trusting it.
#
# About an hour or more: nine site.yml converges (not measured). Logs land in
# <log-dir> (default ~/revert-acceptance-<time>), ready to attach to the issue.

set -eu

REPO=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:-$HOME/revert-acceptance-$(date +%Y%m%d-%H%M)}
RIG_KEY="$HOME/.ssh/rig_runner_ed25519"
mkdir -p "$OUT"

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

WT=$(mktemp -d /tmp/revert-fixture.XXXXXX)
trap 'git -C "$REPO" worktree remove --force "$WT" 2>/dev/null || rm -rf "$WT"' EXIT
git -C "$REPO" worktree add --quiet --detach "$WT" HEAD
cd "$WT"

commit() {
    git -c user.name=revert-fixture -c user.email=fixture@example.invalid \
        commit --quiet --all --message "$1"
    git rev-parse HEAD
}
SITE=ansible/playbooks/site.yml

# ── Fixtures ──────────────────────────────────────────────────────────────
cat >> "$SITE" <<'EOF'

- name: Revert-check fixture (throwaway; docs/ROLLBACK.md § 5)
  hosts: testlxc
  become: true
  gather_facts: false
  tasks:
    - name: Fixture unit
      ansible.builtin.copy:
        dest: /etc/systemd/system/rig-revert-probe.service
        content: |
          [Unit]
          Description=rig revert-check fixture
          [Service]
          ExecStart=/bin/sleep infinity
          [Install]
          WantedBy=multi-user.target
        owner: root
        group: root
        mode: '0644'
      register: rig_probe_unit
    - name: Fixture unit runs, restarted when its file changes
      ansible.builtin.systemd_service:
        name: rig-revert-probe.service
        enabled: true
        state: "{{ 'restarted' if rig_probe_unit is changed else 'started' }}"
        daemon_reload: "{{ rig_probe_unit is changed }}"
EOF
BASE=$(commit "fixture: base")

cat >> "$SITE" <<'EOF'
    - name: Tombstone for the planted cron entry
      ansible.builtin.cron:
        name: rig-revert-plant
        user: "{{ infrastructure_user }}"
        state: absent
    - name: Tombstone for the planted file
      ansible.builtin.file:
        path: /etc/rig-revert-plant.conf
        state: absent
EOF
TOMBSTONES=$(commit "fixture: base with tombstones")

break_unit() {
    sed 's#ExecStart=/bin/sleep infinity#ExecStart=/bin/false#' "$SITE" > "$SITE.new"
    mv "$SITE.new" "$SITE"
    grep -q 'ExecStart=/bin/false' "$SITE" || { echo "fixture: unit not broken" >&2; exit 1; }
}
git checkout --quiet "$BASE"
break_unit
CONTROL=$(commit "fixture: control (unit broken)")

git checkout --quiet "$BASE"
break_unit
cat >> "$SITE" <<'EOF'
    - name: Planted cron entry under a new name
      ansible.builtin.cron:
        name: rig-revert-plant
        minute: "*/5"
        job: /bin/true
        user: "{{ infrastructure_user }}"
    - name: Planted file at a new path
      ansible.builtin.copy:
        dest: /etc/rig-revert-plant.conf
        content: "planted\n"
        owner: root
        group: root
        mode: '0644'
EOF
PLANTED=$(commit "fixture: planted (cron, file, unit broken)")

# ── Runs ──────────────────────────────────────────────────────────────────
# run <name> <tree> <base> [rig_loop options]: the revert check, logged and
# redacted (the rig's webhooks are fake, but the shape is redacted anyway).
run() {
    _name=$1 _tree=$2 _base=$3
    shift 3
    git checkout --quiet "$_tree"
    printf '\n── %s: %s against %s\n' "$_name" "$(git log -1 --format=%s "$_tree")" "$(git log -1 --format=%s "$_base")"
    _rc=0
    sh tests/rig_loop.sh --revert-check "$_base" "$@" > "$OUT/$_name.log" 2>&1 || _rc=$?
    sed -E 's#T[A-Z0-9]{6,}/B[A-Z0-9]{6,}/[A-Za-z0-9]+#[REDACTED]#g' "$OUT/$_name.log" > "$OUT/$_name.log.r"
    mv "$OUT/$_name.log.r" "$OUT/$_name.log"
    printf '   exit %s; log %s\n' "$_rc" "$OUT/$_name.log"
}
verdict() { grep -v '^[[:space:]]*$' "$OUT/$1.log" | tail -1; }
left() { sed -n 's/^leave-behind: //p' "$OUT/$1.log"; }
did() { sed -n 's/^change: //p' "$OUT/$1.log"; }

run planted "$PLANTED" "$BASE" --keep
# The container is still up: ask systemd directly, then destroy it.
_state=$(ANSIBLE_VAULT_PASSWORD_FILE="$WT/tests/lib/no_vault_pass.sh" ANSIBLE_CACHE_PLUGIN=memory \
    ansible testlxc -i ansible/inventory_test/hosts.yml -b -m ansible.builtin.command \
    -a 'systemctl is-active rig-revert-probe.service' 2>/dev/null | tail -1) || true
ssh -i "$RIG_KEY" -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes \
    rig_runner@10.30.40.51 'destroy 199' || fail "could not destroy CT 199 after --keep"

if verdict planted | grep -q 'PASS.*leaves 2 things behind' && [ "$(left planted | wc -l)" -eq 2 ] &&
    left planted | grep -qx 'added cron [^:]*: rig-revert-plant' &&
    left planted | grep -qx 'added file /etc/rig-revert-plant.conf'; then
    pass "planted: PASS; the list is exactly the cron entry and the file"
else fail "planted: $(verdict planted) [$(left planted | paste -sd';' -)]"; fi
# Without this, "active again" proves nothing: the unit may never have broken.
if did planted | grep -qx 'added failed rig-revert-probe.service'; then
    pass "planted: the change left the unit failed"
else fail "planted: the change's footprint does not show the unit failed"; fi
if [ "$_state" = active ]; then
    pass "planted: the unit is active after the revert"
else fail "planted: the unit is '$_state' after the revert"; fi

run control "$CONTROL" "$BASE"
if verdict control | grep -q 'PASS.*leaves nothing behind' && [ -z "$(left control)" ] &&
    did control | grep -qx 'added failed rig-revert-probe.service'; then
    pass "control: PASS; the unit broke and came back; nothing left behind"
else fail "control: $(verdict control) [$(left control | paste -sd';' -)]"; fi

run tombstones "$PLANTED" "$TOMBSTONES"
if verdict tombstones | grep -q 'PASS.*leaves nothing behind' && [ -z "$(left tombstones)" ] &&
    did tombstones | grep -q 'rig-revert-plant'; then
    pass "tombstones: PASS; the plants were seen, then removed; nothing left behind"
else fail "tombstones: $(verdict tombstones) [$(left tombstones | paste -sd';' -)]"; fi

printf '\n'
[ "$failures" -eq 0 ] && { printf 'ACCEPTED — logs in %s\n' "$OUT"; exit 0; }
printf '%s failed — logs in %s\n' "$failures" "$OUT"
exit 1
