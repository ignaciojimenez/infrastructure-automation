#!/bin/sh
# Regression test (PER-215): site.yml refuses a non-Debian host before it
# connects, and lets a Debian host through. Until then site.yml stopped on
# opnsense only by accident — a chgrp to a group FreeBSD lacks — with a FreeBSD
# phase behind it that would have installed packages and written under /etc on
# the firewall.
#
#   tests/unit/site_guard_test.sh
#
# Runs the REAL site.yml against a throwaway inventory whose hosts point at
# 192.0.2.1 (TEST-NET-1, never routed), with BatchMode and no ssh config, so a
# missing guard shows up as a connection attempt that cannot succeed and cannot
# prompt. Asserts on the tasks that ran, not on the file's text: the guard must
# be the only task, on every tag selection, for the refused host. Needs
# ansible-playbook; no host, no vault.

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

GUARD='Refuse non-Debian hosts before connecting'

cat > "$WORK/hosts.ini" <<'EOF'
[bsd]
fakebsd os_family=freebsd

[deb]
fakedeb os_family=debian

[nofamily]
fakenone

[all:vars]
ansible_host=192.0.2.1
ansible_user=nobody
ansible_ssh_common_args='-F /dev/null -o BatchMode=yes -o ConnectTimeout=2'
EOF
: > "$WORK/ansible.cfg"

run() { # <playbook> <limit> <out> [extra args...] → exit status
    pb=$1 limit=$2 out=$3
    shift 3
    # The repo's ansible.cfg is left out on purpose: it reads the vault
    # password from the Keychain, which neither this test nor CI needs.
    (cd "$WORK" && ANSIBLE_CONFIG="$WORK/ansible.cfg" \
        ANSIBLE_ROLES_PATH="$REPO_ROOT/ansible/roles" \
        ANSIBLE_COLLECTIONS_PATH="$REPO_ROOT/ansible/collections:$HOME/.ansible/collections" \
        ANSIBLE_RETRY_FILES_ENABLED=false ANSIBLE_HOST_KEY_CHECKING=false \
        ansible-playbook -i "$WORK/hosts.ini" "$pb" --limit "$limit" "$@") > "$out" 2>&1
}

tasks_of() { sed -n 's/^TASK \[\(.*\)\] \**$/\1/p' "$1"; }

refused() { # <host> <label> [extra args...]
    host=$1 label=$2
    shift 2
    out="$WORK/$host-$label.out"
    if run "$PB/site.yml" "$host" "$out" --check "$@"; then
        fail "site.yml $label on $host: exited 0, expected a refusal"
        return
    fi
    tasks=$(tasks_of "$out")
    if [ "$tasks" = "$GUARD" ] && grep -q 'site.yml builds Debian hosts only' "$out"; then
        pass "site.yml $label on $host: refused by the guard, no other task ran"
    else
        fail "site.yml $label on $host: not refused by the guard; tasks that ran:"
        printf '%s\n' "${tasks:-<none>}" | sed 's/^/        /' >&2
        grep -E 'fatal|ERROR' "$out" | head -3 | cut -c1-200 | sed 's/^/        /' >&2
    fi
}

printf '\n── site.yml refuses non-Debian hosts before connecting\n'
refused fakebsd "untagged"
# The guard is tagged `always`: a tag selection must not slip past it.
refused fakebsd "--tags services" --tags services
refused fakebsd "--tags baseline" --tags baseline
# A host with no os_family is not known to be Debian, so it is refused too.
refused fakenone "untagged"

printf '\n── the guard lets a Debian host through\n'
out="$WORK/fakedeb-guard.out"
if run "$PB/system/site_guard.yml" fakedeb "$out" --check; then
    if grep -qE '^skipping: \[fakedeb\]' "$out"; then
        pass "site_guard.yml on a Debian host: skipped, run succeeded"
    else
        fail "site_guard.yml on a Debian host: succeeded, but the guard task did not report skipping"
    fi
else
    fail "site_guard.yml refused a Debian host"
    grep -E 'fatal|ERROR' "$out" | head -3 | cut -c1-200 | sed 's/^/        /' >&2
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '   PASS\n'
    exit 0
fi
printf '   FAIL (%s)\n' "$failures"
exit 1
