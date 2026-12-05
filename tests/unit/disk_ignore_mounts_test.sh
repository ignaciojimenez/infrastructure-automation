#!/bin/sh
# DISK_IGNORE_MOUNTS (PER-212): a listed mount is reported but never alerts;
# everything else, and every host without the setting, behaves as before.
#
#   tests/unit/disk_ignore_mounts_test.sh

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SCRIPT="$REPO_ROOT/scripts/common/system_health_check.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

BIN="$WORK/bin"
MW="$WORK/maintenance"
mkdir -p "$BIN" "$MW"

# df stub shaped like cwwk on 2026-12-05: a healthy root, a guest disk at
# $FLEET_PCT and the rig's test-container disk at 93%. subvol-198-disk-0-old exists only
# to prove the match is on the whole path.
cat > "$BIN/df" <<'STUB'
#!/bin/sh
f=${FLEET_PCT:-10}
echo "Filesystem Size Used Avail Use% Mounted on"
echo "rpool/ROOT/pve-1 262G 16G 246G ${ROOT_PCT:-7}% /"
echo "rpool/data/subvol-103-disk-0 16G 1.2G 15G ${f}% /rpool/data/subvol-103-disk-0"
echo "rpool/data/subvol-198-disk-0 4.0G 3.7G 323M 93% /rpool/data/subvol-198-disk-0"
echo "rpool/data/subvol-198-disk-0-old 4.0G 3.7G 323M ${BIG_PCT:-10}% /rpool/data/subvol-198-disk-0-old"
STUB
chmod +x "$BIN/df"
PATH="$BIN:$PATH"
export PATH

export NETWORK_PROBE_ATTEMPTS=1 NETWORK_PROBE_TIMEOUT=1 NETWORK_PROBE_RETRY_DELAY=0
export OS_TYPE=debian
export CRITICAL_SERVICES=""
export HEALTH_CHECK_CONF=/nonexistent
export MAINTENANCE_DIR="$MW"

RIG="/rpool/data/subvol-198-disk-0 /rpool/data/subvol-199-disk-0"

# Runs only the disk check, so the exit code is that check's alone and not
# whatever the laptop's own services, memory or network say. Arguments are
# NAME=value pairs passed through env, so the df stub sees them in every shell.
# The cut point is the main call section, found as link_speed_exit_test does.
main_line=$(grep -nE '^check_uptime([^(]|$)' "$SCRIPT" | head -1 | cut -d: -f1)
if [ -z "$main_line" ]; then
    printf '   ✗ could not locate the main call section (no check_uptime call line)\n'
    exit 1
fi
sed -n "1,$((main_line - 1))p" "$SCRIPT" > "$WORK/funcs.sh"
run_disk() {
    # shellcheck disable=SC2016  # literal: written for another shell to expand
    env "$@" sh -c '. "$1"; check_disk_usage' _ "$WORK/funcs.sh" > "$WORK/out" 2>&1
    rc=$?
}
out() { sed 's/\x1b\[[0-9;]*m//g' "$WORK/out"; }

printf '\n── check_disk_usage DISK_IGNORE_MOUNTS\n'

# Must keep: the setting unset is today's behaviour exactly.
unset DISK_IGNORE_MOUNTS
run_disk
if out | grep -q '❌ Disk /rpool/data/subvol-198-disk-0: 93% (above 85%)' && [ "$rc" -ne 0 ]; then
    pass "unset: the rig disk at 93% still alerts and fails the check"
else
    fail "unset changed behaviour (rc=$rc)"; out >&2
fi

# Must stop: the line that paged on 2026-12-05.
export DISK_IGNORE_MOUNTS="$RIG"
run_disk
if out | grep -q 'Disk /rpool/data/subvol-198-disk-0: 93% (not alerted' \
    && ! out | grep -q '❌' && [ "$rc" -eq 0 ]; then
    pass "listed: the rig disk is reported, not alerted, and the check passes"
else
    fail "listed rig disk still alerted (rc=$rc)"; out >&2
fi

# Must keep: a guest that matters still alerts with the list set.
run_disk FLEET_PCT=93
if out | grep -q '❌ Disk /rpool/data/subvol-103-disk-0: 93% (above 85%)' && [ "$rc" -ne 0 ]; then
    pass "listed: agent-lxc's disk at 93% still alerts"
else
    fail "an unlisted guest disk did not alert (rc=$rc)"; out >&2
fi

# Must keep: the hypervisor's own root still alerts.
run_disk ROOT_PCT=93
if out | grep -q '❌ Disk /: 93% (above 85%)' && [ "$rc" -ne 0 ]; then
    pass "listed: / at 93% still alerts"
else
    fail "/ did not alert (rc=$rc)"; out >&2
fi

# Must keep: whole-path match, so subvol-198-disk-0 does not hide subvol-198-disk-0-old.
run_disk BIG_PCT=93
if out | grep -q '❌ Disk /rpool/data/subvol-198-disk-0-old: 93% (above 85%)' && [ "$rc" -ne 0 ]; then
    pass "listed: a mount that merely starts with a listed one still alerts"
else
    fail "prefix match hid subvol-198-disk-0-old (rc=$rc)"; out >&2
fi

# Must keep: the maintenance window still governs mounts that are not listed.
printf '%s update_ha pid=1\n' "$(( $(date +%s) + 300 ))" > "$MW/disk-usage"
run_disk FLEET_PCT=90
if out | grep -q '⚠️.*Disk /rpool/data/subvol-103-disk-0: 90%.*update_ha' && [ "$rc" -eq 0 ]; then
    pass "listed: a window still downgrades an unlisted disk below the ceiling"
else
    fail "window no longer applies to unlisted disks (rc=$rc)"; out >&2
fi
run_disk FLEET_PCT=96
if out | grep -q '❌ Disk /rpool/data/subvol-103-disk-0: 96%' && [ "$rc" -ne 0 ]; then
    pass "listed: the 95% ceiling still overrides a window on an unlisted disk"
else
    fail "ceiling no longer applies to unlisted disks (rc=$rc)"; out >&2
fi
rm -f "$MW/disk-usage"

# A host config file is how cwwk receives the list, so prove that path too.
unset DISK_IGNORE_MOUNTS
printf 'DISK_IGNORE_MOUNTS="%s"\n' "$RIG" > "$WORK/health_check.conf"
run_disk HEALTH_CHECK_CONF="$WORK/health_check.conf"
if out | grep -q 'subvol-198-disk-0: 93% (not alerted' && [ "$rc" -eq 0 ]; then
    pass "the list is read from health_check.conf"
else
    fail "health_check.conf list not applied (rc=$rc)"; out >&2
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '✅ disk ignore mounts: all checks passed\n'
    exit 0
fi
printf '❌ disk ignore mounts: %s check(s) failed\n' "$failures"
exit 1
