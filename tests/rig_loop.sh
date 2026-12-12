#!/bin/sh
# One command: create -> converge -> verify -> destroy, against a disposable
# test container. Runs ON THE WORKBENCH (TODO 3b, docs/TESTING_GOALS.md goal 1).
#
#   tests/rig_loop.sh                      # site.yml against CT 199 (Debian 13)
#   tests/rig_loop.sh --deb12              # ... against CT 198 (Debian 12, the Pis)
#   tests/rig_loop.sh path/to/playbook.yml # any playbook, same loop
#   tests/rig_loop.sh --keep               # leave the container up to poke at
#   tests/rig_loop.sh --function homeassistant --deb12   # and deploy that role
#   tests/rig_loop.sh --revert-check origin/main         # does a revert return the host?
#   tests/rig_loop.sh --tree <dir>         # converge that tree, judged by this rig
#
# Why it exists, and why here: a cloud session can clone, edit and open a PR.
# What it can never do is reach this LAN and prove a change converges on a real
# host. That is the one thing the workbench has that a cloud session does not,
# so this loop is what makes the box more than a worse cloud session.
#
# What a PASS means: the playbook converged a FRESH container with failed=0,
# and a second run, on fresh SSH connections, reported changed=0. It proves
# "this deploys", never "this works" — the rig's vault is fake, so nothing
# reaches Slack, healthchecks.io or Home Assistant. See TESTING_GOALS.md.
#
# Without --function the container's primary_function is `test`, which no role
# answers to: a PASS then covers the base system and monitoring, and NO service
# role. --function <name> deploys that function's role too, with the fleet's
# own ansible/inventory/group_vars/<name>.yml, from a copy of the test inventory
# (services.yml loads that file from inventory_dir, which the test inventory
# does not have). The vault stays the test one: a fleet value that needs a real
# secret gets the fake.
#
# Steps:
#   1. destroy, then create, over the rig_ct grant (ssh rig_runner@cwwk). The
#      container is always fresh: converging one left over from an earlier run
#      would prove nothing about a new host. `create` installs this box's key.
#   2. check the host answering at that address IS the test container
#   3. converge, via ansible/inventory_test/ ONLY
#   4. converge again; require changed=0
#   5. destroy — always, on success, failure or Ctrl-C, unless --keep
#
# --revert-check <base> replaces steps 3 and 4 (docs/ROLLBACK.md § 3). It asks
# what reverting this tree would leave on a host, before anyone has to:
#   3a. converge <base> (main, as a commit, from a `git archive` of it);
#       require failed=0, then snapshot the host (S0)
#   3b. converge this tree; its result is reported, not required. Snapshot,
#       and print what it changed as `change:` lines: an empty leave-behind
#       list is evidence only when this one shows the change was seen
#   3c. converge <base> again, and snapshot the host (S1)
#   4.  print S1 - S0 as `leave-behind:` lines (tests/lib/rig_snapshot.sh
#       says what a snapshot holds and what it cannot see)
# A PASS means <base> converged again with failed=0. The list does not fail
# the run: some changes are one-way on purpose, and that is a review call.
#
# --tree <dir> converges <dir> instead of the tree this script sits in: its
# playbooks, roles, inventories, ansible.cfg and git history. The rig's own
# scripts (this file, tests/lib/rig_snapshot.sh, tests/lib/no_vault_pass.sh)
# still come from beside this file. That split is what the builder relies on:
# it runs main's copy of the rig against an attempt's worktree, so an attempt
# cannot edit the scripts that judge it (PER-234). The builder copies exactly
# those three files from main (RIG_JUDGE_FILES in fleet_builder_run.sh.j2): a
# new file this script reads goes on that list, or the builder's rig fails.
#
# Exit 0 only when every step passed AND the container was destroyed.

set -eu

# RIG_HOME: the judge, where this script and its helpers live. REPO: the tree
# it converges, the same one unless --tree names another.
RIG_HOME=$(cd "$(dirname "$0")/.." && pwd)
REPO=$RIG_HOME
TREE=""

# The hypervisor, by address: the workbench has no mDNS resolver.
HYPERVISOR=10.30.40.51
RIG_USER=rig_runner
RIG_KEY="$HOME/.ssh/rig_runner_ed25519"

# The only two targets. Literal, so there is no way to aim this at anything
# else: the VMIDs are the only two the rig_ct grant accepts, and the hostnames
# are what step 2 insists on finding.
VMID=199
HOST=testlxc
KEEP=0
FUNCTION=""
REVERT_BASE=""
PLAYBOOK=""

say()  { printf '\n\033[0;32m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[0;33mwarn:\033[0m %s\n' "$1" >&2; }
die()  { printf '\033[0;31merror:\033[0m %s\n' "$1" >&2; exit 1; }

usage() { sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --deb12) VMID=198; HOST=test-deb12 ;;
        --keep)  KEEP=1 ;;
        --function)
            [ $# -ge 2 ] || { warn "--function needs a name"; usage 1; }
            FUNCTION=$2; shift ;;
        --revert-check)
            [ $# -ge 2 ] || { warn "--revert-check needs a base commit"; usage 1; }
            REVERT_BASE=$2; shift ;;
        --tree)
            [ $# -ge 2 ] || { warn "--tree needs a directory"; usage 1; }
            TREE=$2; shift ;;
        -h|--help) usage 0 ;;
        -*) warn "unknown option: $1"; usage 1 ;;
        *)  PLAYBOOK="$1" ;;
    esac
    shift
done

if [ -n "$TREE" ]; then
    REPO=$(cd "$TREE" 2>/dev/null && pwd) || die "--tree '$TREE': no such directory"
    [ -d "$REPO/ansible/playbooks" ] || die "--tree '$TREE': no ansible/playbooks in it"
fi
INVENTORY="$REPO/ansible/inventory_test/hosts.yml"
PLAYBOOK=${PLAYBOOK:-"$REPO/ansible/playbooks/site.yml"}
[ -f "$PLAYBOOK" ] || die "no such playbook: $PLAYBOOK"
if [ -n "$FUNCTION" ]; then
    # The name becomes a path and an extra var: letters, digits, _ only.
    case "$FUNCTION" in
        *[!a-z0-9_]*) die "--function '$FUNCTION': lowercase letters, digits and _ only" ;;
    esac
    [ -f "$REPO/ansible/inventory/group_vars/$FUNCTION.yml" ] ||
        [ -d "$REPO/ansible/roles/services/$FUNCTION" ] ||
        die "--function '$FUNCTION': no group_vars/$FUNCTION.yml and no roles/services/$FUNCTION"
fi
PLAYBOOK=$(cd "$(dirname "$PLAYBOOK")" && pwd)/$(basename "$PLAYBOOK")
# --revert-check: <base> must name a commit, and the playbook must sit in the
# repo so that <base> has its own copy of it. Checked before the lock, so a
# typo touches no container.
BASE_SHA=""
PLAYBOOK_REL=""
if [ -n "$REVERT_BASE" ]; then
    BASE_SHA=$(git -C "$REPO" rev-parse --verify --quiet "$REVERT_BASE^{commit}") ||
        die "--revert-check '$REVERT_BASE': not a commit in $REPO"
    case "$PLAYBOOK" in
        "$REPO"/*) PLAYBOOK_REL=${PLAYBOOK#"$REPO"/} ;;
        *) die "--revert-check: $PLAYBOOK is outside $REPO, so '$REVERT_BASE' has no copy of it" ;;
    esac
fi
[ -r "$RIG_KEY" ] || die "no $RIG_KEY — this runs on the workbench, as the agent account (see docs/WORKBENCH.md)"
command -v ansible-playbook >/dev/null 2>&1 || die "ansible-playbook not on PATH — converge the workbench role"

# Several Remote Control sessions share this box. Two loops on one VMID would
# destroy each other's container mid-converge, and the failure would look like
# a playbook bug. mkdir is atomic; the trap removes it.
LOCK="/tmp/rig_loop.$VMID.lock"
mkdir "$LOCK" 2>/dev/null \
    || die "CT $VMID is in use by another rig_loop (or a stale lock: rmdir $LOCK)"

RUN_DIR=$(mktemp -d /tmp/rig.XXXXXX)

# --function: the test inventory, plus the function's fleet group_vars.
# Copied, so the checked-in test inventory never gains a fleet file, and so
# inventory_dir (where services.yml and the vault lookup look) is the copy.
# The copy sits beside inventory_test, at the same depth: roles reach repo
# files as {{ inventory_dir }}/../../scripts/..., which from /tmp is nothing.
# .gitignore covers it; cleanup removes it. Made per tree (<tree> is the repo,
# or --revert-check's copy of <base>), so each converge gets its own tree's
# group_vars. Prints the copy's directory.
function_inventory() {
    _inv=$(mktemp -d "$1/ansible/.rig_inventory.XXXXXX")
    mkdir -p "$_inv/group_vars"
    cp "$1/ansible/inventory_test/hosts.yml" "$_inv/hosts.yml"
    # -L: group_vars/all/main.yml is a relative symlink to the fleet's, which
    # would dangle in the copy, leave infrastructure_user (so ansible_user)
    # undefined, and fail every connection.
    cp -RL "$1/ansible/inventory_test/group_vars/all" "$_inv/group_vars/all"
    if [ -f "$1/ansible/inventory/group_vars/$FUNCTION.yml" ]; then
        cp "$1/ansible/inventory/group_vars/$FUNCTION.yml" "$_inv/group_vars/"
    fi
    echo "$_inv"
}
EXTRA_VARS=""
INV_DIR=""
if [ -n "$FUNCTION" ]; then
    INV_DIR=$(function_inventory "$REPO")
    INVENTORY="$INV_DIR/hosts.yml"
    # Extra vars beat the inventory's host-level `primary_function: test`.
    EXTRA_VARS="primary_function=$FUNCTION"
fi

rig() {
    ssh -i "$RIG_KEY" -o IdentitiesOnly=yes -o IdentityAgent=none \
        -o ControlPath=none -o BatchMode=yes -o ConnectTimeout=10 \
        -o StrictHostKeyChecking=accept-new \
        "$RIG_USER@$HYPERVISOR" "$1"
}

DESTROYED=0
VERDICT=""
cleanup() {
    rc=$?
    trap - EXIT INT TERM
    if [ "$KEEP" = 1 ]; then
        warn "--keep: CT $VMID ($HOST) left running. Destroy it with: ssh -i $RIG_KEY $RIG_USER@$HYPERVISOR 'destroy $VMID'"
    elif rig "destroy $VMID"; then
        DESTROYED=1
    else
        # A leaked container is a failure even when the converge passed: the
        # next run's `create` would say "exists" and test nothing.
        warn "DESTROY FAILED — CT $VMID may still exist"
        rc=1
    fi
    rm -rf "${RUN_DIR:?}"
    [ -z "$INV_DIR" ] || rm -rf "${INV_DIR:?}"
    rmdir "$LOCK" 2>/dev/null || true
    if [ "$rc" -eq 0 ]; then
        say "PASS — ${VERDICT:-$HOST converged from fresh${FUNCTION:+ with the $FUNCTION role} and reported changed=0 on the second run}$([ "$DESTROYED" = 1 ] && echo '; container destroyed')"
    else
        printf '\n\033[0;31m==> FAIL\033[0m (exit %s)%s\n' "$rc" \
            "$([ "$DESTROYED" = 1 ] && echo ' — container destroyed')" >&2
    fi
    exit "$rc"
}
# dash runs an EXIT trap on `exit`, not on death by signal — so turn the
# signals into exits, or Ctrl-C would leak the container.
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Every Ansible run below uses the rig's own settings, not the laptop's:
#   * no vault password — the rig's vault is plaintext; see the script for why
#     this still has to be set, and how it fails closed on the fleet vault
#   * an in-memory fact cache — ansible.cfg caches facts for an hour, and a
#     recreated container would otherwise inherit its predecessor's
#   * no retry files
export ANSIBLE_VAULT_PASSWORD_FILE="$RIG_HOME/tests/lib/no_vault_pass.sh"
export ANSIBLE_CACHE_PLUGIN=memory
export ANSIBLE_RETRY_FILES_ENABLED=false
cd "$REPO"

# Each pass gets its own SSH control socket. ansible.cfg keeps a master open
# for 10 minutes, and a live master keeps serving a session whose key has just
# been removed — a run that locked itself out would look healthy until the
# socket expired. A fresh socket per pass means pass 2 authenticates anew, so
# changed=0 also proves the key survived pass 1.
ssh_args_for() {
    echo "-o ControlMaster=auto -o ControlPersist=60s -o ControlPath=$RUN_DIR/cm-$1-%C"
}

# --revert-check: <base> as a tree of its own, from git rather than a checkout,
# so the repo's working tree and index are never touched. It carries its own
# ansible.cfg, roles, inventory_test and group_vars; only the vault password
# script comes from here, and it decrypts nothing either way.
BASE_DIR=""
BASE_INVENTORY=""
if [ -n "$BASE_SHA" ]; then
    BASE_DIR="$RUN_DIR/base"
    mkdir "$BASE_DIR"
    git -C "$REPO" archive --format=tar -o "$RUN_DIR/base.tar" "$BASE_SHA" ||
        die "could not export $REVERT_BASE"
    tar -xf "$RUN_DIR/base.tar" -C "$BASE_DIR" || die "could not unpack $REVERT_BASE"
    [ -f "$BASE_DIR/$PLAYBOOK_REL" ] || die "$REVERT_BASE has no $PLAYBOOK_REL"
    BASE_INVENTORY="$BASE_DIR/ansible/inventory_test/hosts.yml"
    if [ -n "$FUNCTION" ]; then
        BASE_INVENTORY="$(function_inventory "$BASE_DIR")/hosts.yml"
    fi
fi

# ------------------------------------------------------------------
say "Fresh CT $VMID ($HOST): destroy, then create"
rig "destroy $VMID"
rig "create $VMID"

# A recreated container has a new host key; the old entry would fail the
# connection rather than protect it.
IP=$(ansible-inventory -i "$INVENTORY" --host "$HOST" 2>/dev/null \
    | sed -n 's/.*"ansible_host": *"\([0-9.]*\)".*/\1/p')
[ -n "$IP" ] || die "could not read ansible_host for $HOST from $INVENTORY"
ssh-keygen -R "$IP" >/dev/null 2>&1 || true

# ------------------------------------------------------------------
say "Checking that $IP is the test container"
# Asked through Ansible with the inventory's own key and user, so this also
# proves the connection every later step depends on.
_name=""
_try=0
while [ "$_try" -lt 30 ]; do
    # Not `-o`: the oneline callback is deprecated and goes in ansible-core
    # 2.23. The default format is "<host> | CHANGED | rc=0 >>" then stdout.
    _name=$(ANSIBLE_SSH_ARGS="$(ssh_args_for probe)" \
        ansible "$HOST" -i "$INVENTORY" -m ansible.builtin.command -a hostname 2>/dev/null \
        | sed -n '/ | CHANGED | rc=0 >>$/{n;p;}') || true
    [ -n "$_name" ] && break
    _try=$((_try + 1))
    sleep 2
done
if [ -z "$_name" ]; then
    # The loop hides Ansible's stderr while it waits; once it gives up, the
    # reason is the one thing worth showing. An inventory that cannot resolve
    # the connection user fails here exactly like a dead sshd would.
    ANSIBLE_SSH_ARGS="$(ssh_args_for probe)" \
        ansible "$HOST" -i "$INVENTORY" -m ansible.builtin.command -a hostname 2>&1 |
        grep -v '^[[:space:]]*$' | tail -5 >&2 || true
    die "$HOST ($IP) never answered over SSH (Ansible's last words above)"
fi
case "$_name" in
    "$HOST") : ;;
    *) die "$IP answers as '$_name', not '$HOST'. Refusing to converge it." ;;
esac
say "$IP is $_name"

# ------------------------------------------------------------------
# converge <pass> [<tree> <inventory> <playbook>] runs the playbook from
# <tree> (default: this repo), so that tree's ansible.cfg and roles apply,
# streaming its output, and leaves the exit code and the recap line for $HOST
# behind. POSIX sh has no pipefail, so the exit code is carried out of the
# pipe in a file — and captured with `||`, because the brace group inherits
# `set -e` and would otherwise exit before recording it.
converge() {
    _pass=$1
    _tree=${2:-$REPO}
    _inv=${3:-$INVENTORY}
    _pb=${4:-$PLAYBOOK}
    _log="$RUN_DIR/converge-$_pass.log"
    say "Converge $_pass: $(basename "$_pb")${2:+ from $_tree} -> $HOST"
    { _rc=0
      ( cd "$_tree" && ANSIBLE_SSH_ARGS="$(ssh_args_for "$_pass")" \
          ansible-playbook -i "$_inv" --limit "$HOST" ${EXTRA_VARS:+-e "$EXTRA_VARS"} "$_pb" ) || _rc=$?
      echo "$_rc" > "$RUN_DIR/rc-$_pass"; } 2>&1 | tee "$_log"
    RC=$(cat "$RUN_DIR/rc-$_pass")
    # No recap line is a failure, not a pass: a syntax error, or a playbook
    # whose hosts never matched $HOST, prints none.
    RECAP=$(grep -E "^${HOST}[[:space:]]+: ok=" "$_log" | tail -1 || true)
}

recap_val() {
    printf '%s\n' "$RECAP" | sed -n "s/.*[[:space:]]$1=\([0-9][0-9]*\).*/\1/p"
}

# Why the last converge failed, or nothing when it passed.
converge_failure() {
    if [ -z "$RECAP" ]; then
        echo "no PLAY RECAP line for $HOST (exit $RC)"
        return 0
    fi
    _failed=$(recap_val failed)
    _unreach=$(recap_val unreachable)
    if [ "$RC" -ne 0 ] || [ "${_failed:-x}" != 0 ] || [ "${_unreach:-x}" != 0 ]; then
        echo "exit $RC, failed=${_failed:-?}, unreachable=${_unreach:-?}"
    fi
}

check_pass() {
    _why=$(converge_failure)
    [ -z "$_why" ] || die "converge $1 failed: $_why"
}

# snapshot <n>: tests/lib/rig_snapshot.sh run on $HOST as root, fetched to
# $RUN_DIR/snapshot-<n>. scripts_dir is left for Ansible to fill in from the
# inventory, so it is the path the roles deployed to. The output is written
# under /root, which the snapshot does not read.
snapshot() {
    _remote=/root/rig_snapshot.$1
    say "Snapshot $1 of $HOST"
    if ANSIBLE_SSH_ARGS="$(ssh_args_for "snap$1")" ansible "$HOST" -i "$INVENTORY" -b \
            -m ansible.builtin.script -a "$RIG_HOME/tests/lib/rig_snapshot.sh take $_remote {{ scripts_dir }}" \
            > "$RUN_DIR/snapshot-$1.log" 2>&1 &&
        ANSIBLE_SSH_ARGS="$(ssh_args_for "snap$1")" ansible "$HOST" -i "$INVENTORY" -b \
            -m ansible.builtin.fetch -a "src=$_remote dest=$RUN_DIR/snapshot-$1 flat=true" \
            >> "$RUN_DIR/snapshot-$1.log" 2>&1 &&
        [ -s "$RUN_DIR/snapshot-$1" ]; then
        return 0
    fi
    grep -v '^[[:space:]]*$' "$RUN_DIR/snapshot-$1.log" | tail -5 >&2 || true
    return 1
}

if [ -n "$BASE_SHA" ]; then
    _base="$REVERT_BASE ($(printf '%s' "$BASE_SHA" | cut -c1-7))"
    # <base> must converge a fresh host on its own: otherwise there is no
    # state to return to, and nothing to compare against.
    converge base-1 "$BASE_DIR" "$BASE_INVENTORY" "$BASE_DIR/$PLAYBOOK_REL"
    check_pass "base-1 ($_base)"
    snapshot 0 || die "snapshot 0 failed (above)"

    converge change
    _why=$(converge_failure)
    [ -z "$_why" ] ||
        warn "converge change failed ($_why). Reported, not required: the question is whether $_base comes back"
    # What the change did to the host, as the snapshot sees it. An empty
    # leave-behind list means something only when this one shows the change.
    if snapshot change &&
        sh "$RIG_HOME/tests/lib/rig_snapshot.sh" diff "$RUN_DIR/snapshot-0" "$RUN_DIR/snapshot-change" \
            > "$RUN_DIR/footprint"; then
        say "The change did, as the snapshot sees it ($(wc -l < "$RUN_DIR/footprint" | tr -d ' ') lines):"
        sed 's/^/change: /' "$RUN_DIR/footprint"
    else
        warn "no snapshot after the change; carrying on to the revert"
    fi

    converge base-2 "$BASE_DIR" "$BASE_INVENTORY" "$BASE_DIR/$PLAYBOOK_REL"
    _back=$(converge_failure)
    snapshot 1 || die "${_back:+$_base did not converge again ($_back), and }snapshot 1 failed (above)"

    sh "$RIG_HOME/tests/lib/rig_snapshot.sh" diff "$RUN_DIR/snapshot-0" "$RUN_DIR/snapshot-1" \
        > "$RUN_DIR/leave_behind" || die "could not compare the two snapshots"
    _n=$(wc -l < "$RUN_DIR/leave_behind" | tr -d ' ')
    if [ "$_n" -eq 0 ]; then
        _left="the revert leaves nothing behind"
        say "Converging $_base again restored everything the snapshot covers"
    else
        _left="the revert leaves $_n things behind (the leave-behind: lines above)"
        say "Converging $_base again did not undo:"
        sed 's/^/leave-behind: /' "$RUN_DIR/leave_behind"
    fi
    [ -z "$_back" ] || die "$_base did not converge again after the change: $_back"
    VERDICT="$_base converged again with failed=0 after the change; $_left"
    exit 0
fi

converge 1
check_pass 1

converge 2
check_pass 2
_changed=$(recap_val changed)
if [ "${_changed:-x}" != 0 ]; then
    # Name the tasks, so the report says what is not idempotent rather than
    # only that something is.
    warn "tasks that changed on the second run:"
    awk '/^TASK \[/ { t = $0; sub(/ \*+$/, "", t) } /^changed: / { print "  " t }' \
        "$RUN_DIR/converge-2.log" | sort -u >&2
    die "converge 2 reported changed=${_changed:-?} — not idempotent"
fi
say "Converge 2: changed=0"
