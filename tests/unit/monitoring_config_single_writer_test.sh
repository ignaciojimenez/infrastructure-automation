#!/bin/sh
# Regression test (PER-181): health_check.conf and runaway_ignore have one
# writer, and site.yml reaches it as well as deploy_monitoring.yml. Until then
# only the standalone playbook wrote them, so a host built with site.yml alone
# watched the script's default services instead of its own.
#
#   tests/unit/monitoring_config_single_writer_test.sh
#
# Runs the REAL entry points, not a stand-in, with connection=local and
# `--tags monitoring_config --skip-tags always`: only the writer's four tasks
# run, the `always` plays (bootstrap, preflight, fact gathering) do not, and
# nothing touches this machine outside $WORK. monitoring_config_dir is pointed
# at $WORK by extra var, which outranks the writer's block var; the dir's own
# Debian/FreeBSD choice is therefore not covered here. Needs ansible-playbook;
# no host, no vault. The suite runs from the repo, so its ansible.cfg applies,
# and that names bin/vault_pass.sh: a macOS Keychain call that exits 1 on
# Linux and aborts Ansible before any play. The vault password is therefore
# tests/lib/no_vault_pass.sh, as in the rig: the suite runs on the workbench,
# and anything reaching for the fleet's vault fails closed.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
PB="$REPO_ROOT/ansible/playbooks"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

command -v ansible-playbook > /dev/null 2>&1 || { fail "ansible-playbook not on PATH"; exit 1; }

# The four task names in the writer, in order. Anything else selected by the
# tag would be a task touching this machine, so the run is checked against it.
WRITER_TASKS='Ensure monitoring config directory exists
Deploy the critical-service and disk-ignore lists where inventory defines one
Remove the health-check config where inventory defines neither list
Deploy the runaway-check ignore list'

run() { # <entry playbook> <out dir> <extra-vars JSON> → exit status
    mkdir -p "$2"
    ANSIBLE_LOCALHOST_WARNING=false ANSIBLE_INVENTORY_UNPARSED_WARNING=false \
        ANSIBLE_RETRY_FILES_ENABLED=false \
        ANSIBLE_VAULT_PASSWORD_FILE="$REPO_ROOT/tests/lib/no_vault_pass.sh" \
        ansible-playbook -i localhost, -c local "$PB/$1" \
        --tags monitoring_config --skip-tags always \
        -e ansible_become=false -e os_family=debian -e "$3" \
        -e monitoring_config_dir="$2" > "$2.out" 2>&1
}

check_entry() { # <entry playbook> <out dir> <extra-vars JSON>
    if run "$1" "$2" "$3"; then
        pass "$1 ran"
    else
        fail "$1 failed"; tail -15 "$2.out" | sed 's/^/        /' >&2
        return
    fi
    tasks=$(sed -n 's/^TASK \[\(.*\)\] \**$/\1/p' "$2.out")
    if [ "$tasks" = "$WRITER_TASKS" ]; then
        pass "$1 reaches the writer, and nothing else runs"
    else
        fail "$1 ran other tasks than the writer's four:"
        printf '%s\n' "${tasks:-<none>}" | sed 's/^/        /' >&2
    fi
}

same_files() { # <label> <dir a> <dir b>
    if [ ! -f "$2/runaway_ignore" ]; then
        fail "$1: site.yml wrote no runaway_ignore, nothing to compare"
    elif diff -r "$2" "$3" > "$WORK/diff" 2>&1; then
        pass "$1: site.yml and deploy_monitoring.yml render the same files"
    else
        fail "$1: the two entry points render different files"
        sed 's/^/        /' "$WORK/diff" >&2
    fi
}

printf '\n── one writer in the tree\n'

for name in health_check.conf runaway_ignore; do
    writers=$(grep -rlE "(dest|path): .*/$name\"?\$" "$REPO_ROOT/ansible")
    if [ "$writers" = "$PB/tasks/monitoring_config.yml" ]; then
        pass "$name is written only in tasks/monitoring_config.yml"
    else
        fail "$name writers: $(printf '%s' "$writers" | tr '\n' ' ')"
    fi
done

printf '\n── a host with both lists (cwwk-shaped)\n'

# enable_rig_access with no rig_access_vmids: forces the lookup of the rig
# role's defaults through playbook_dir from each entry point.
VARS='{"enable_rig_access": true, "critical_services": ["ssh", "cron"],
       "runaway_ignore": ["tar", "Plex Transcoder"]}'
for pb in site.yml deploy_monitoring.yml; do
    check_entry "$pb" "$WORK/full/$pb" "$VARS"
done
conf="$WORK/full/site.yml/health_check.conf"
if grep -qx 'CRITICAL_SERVICES="ssh cron"' "$conf" 2>/dev/null \
    && grep -qx 'DISK_IGNORE_MOUNTS="/rpool/data/subvol-198-disk-0 /rpool/data/subvol-199-disk-0"' "$conf"; then
    pass "site.yml writes CRITICAL_SERVICES and the rig's DISK_IGNORE_MOUNTS"
else
    fail "site.yml's health_check.conf lacks the inventory lists"
fi
if grep -qx 'Plex Transcoder' "$WORK/full/site.yml/runaway_ignore" 2>/dev/null; then
    pass "site.yml writes runaway_ignore, one name per line"
else
    fail "site.yml's runaway_ignore lacks the inventory list"
fi
same_files "both lists" "$WORK/full/site.yml" "$WORK/full/deploy_monitoring.yml"

printf '\n── a host with neither list\n'

# A stale config left from an earlier inventory must go, from both paths.
for pb in site.yml deploy_monitoring.yml; do
    mkdir -p "$WORK/none/$pb"
    echo 'CRITICAL_SERVICES="stale"' > "$WORK/none/$pb/health_check.conf"
    check_entry "$pb" "$WORK/none/$pb" '{}'
    if [ -e "$WORK/none/$pb/health_check.conf" ]; then
        fail "$pb left a stale health_check.conf behind"
    else
        pass "$pb removes a stale health_check.conf"
    fi
done
same_files "neither list" "$WORK/none/site.yml" "$WORK/none/deploy_monitoring.yml"

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '   PASS\n'
    exit 0
fi
printf '   FAIL (%s)\n' "$failures"
exit 1
