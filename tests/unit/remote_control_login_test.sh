#!/bin/sh
# Workbench Remote Control names a lapsed claude.ai login (PER-160), and pages
# days before the login's end date (PER-233).
#
#   tests/unit/remote_control_login_test.sh
#
# Renders the probe and the check. The probe runs against a stubbed `claude`
# whose `auth status --json` output is set per case (jq is real); the check runs
# against a stubbed pgrep and state files written here.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TPL="$REPO_ROOT/ansible/roles/services/workbench/templates"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

mkdir -p "$WORK/bin" "$WORK/state"
python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TPL/check_remote_control.sh.j2" "$WORK/check.sh" \
    workbench_tmux_session=workbench workbench_agent_user=builder workbench_login_warn_days=10 || exit 1

# pgrep that finds everything, so only the login state can make the check fail.
printf '#!/bin/sh\necho 4242\n' > "$WORK/bin/pgrep"
printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/tmux"
chmod +x "$WORK/bin/pgrep" "$WORK/bin/tmux"

NOW=$(date +%s)
DAY=86400
# A login-expiry line as the probe writes it: <checked> <ends> <iso>.
expiry() { printf '%s %s %s\n' "$1" "$2" "$3" > "$WORK/expiry"; }
run_check() {
    out=$(PATH="$WORK/bin:$PATH" CLAUDE_RC_LOGIN_MARKER="$WORK/${1:-none}" \
        CLAUDE_RC_LOGIN_EXPIRY="$WORK/expiry" sh "$WORK/check.sh")
    rc=$?
}
# The fix it prints works when pasted on the laptop (PER-238): a terminal for
# the pasted code, and the absolute path, since a non-interactive ssh never
# puts ~/.local/bin on PATH.
check_fix() {
    if printf '%s' "$out" | grep -qF 'run: ssh -t builder@'; then
        pass "$1: the fix uses ssh -t"
    else
        fail "$1: no 'ssh -t' in: $out"
    fi
    if printf '%s' "$out" | grep -qF "'/home/builder/.local/bin/claude auth login'"; then
        pass "$1: the fix runs claude by its absolute path"
    else
        fail "$1: no '/home/builder/.local/bin/claude auth login' in: $out"
    fi
}

printf '\n── Marker present: the login is named, even with tmux and claude running\n'
: > "$WORK/marker"
expiry "$NOW" $((NOW + 30 * DAY + 600)) 2027-01-03T04:50:02.433Z
run_check marker
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'claude.ai login missing for builder'; then
    pass "exit 1 with the login message"
else
    fail "marker: rc=$rc out=$out"
fi
check_fix "the login-missing message"

printf '\n── Marker absent, login ends in 30 days: OK, with the end date\n'
run_check
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q '^OK: Remote Control up' \
    && printf '%s' "$out" | grep -qF 'login ends in 30 days (2027-01-03T04:50:02.433Z)'; then
    pass "healthy session reports OK and the days left"
else
    fail "no marker: rc=$rc out=$out"
fi

printf '#!/bin/sh\nexit 1\n' > "$WORK/bin/pgrep"
expiry "$NOW" $((NOW + 2 * DAY)) 2026-12-14T00:00:00.000Z
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'no tmux server'; then
    pass "a session that is down reports that before a coming end date"
else
    fail "no tmux: rc=$rc out=$out"
fi
printf '#!/bin/sh\necho 4242\n' > "$WORK/bin/pgrep"

printf '\n── The end date pages ahead (PER-233)\n'
expiry "$NOW" $((NOW + 5 * DAY + 600)) 2026-12-17T10:00:00.000Z
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'login for builder ends in 5 day(s), by 2026-12-17T10:00:00.000Z' \
    && printf '%s' "$out" | grep -q "claude auth login"; then
    pass "5 days left: exit 1, names the date and the fix"
else
    fail "5 days: rc=$rc out=$out"
fi
check_fix "the ends-in-5-days warning"

expiry "$NOW" $((NOW + 10 * DAY - 3600)) x
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'ends in 9 day(s)'; then
    pass "just inside 10 days pages"
else
    fail "10 days - 1 h: rc=$rc out=$out"
fi

expiry "$NOW" $((NOW + 10 * DAY + 3600)) x
run_check
if [ "$rc" -eq 0 ]; then
    pass "just outside 10 days stays OK"
else
    fail "10 days + 1 h: rc=$rc out=$out"
fi

expiry "$NOW" $((NOW - 3600)) 2026-12-12T08:00:00.000Z
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'reached its end date (2026-12-12T08:00:00.000Z)'; then
    pass "a passed end date says so"
else
    fail "passed: rc=$rc out=$out"
fi

printf '\n── Not knowing the end date is not OK\n'
expiry "$NOW" unknown -
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'login end date unknown for builder' \
    && printf '%s' "$out" | grep -q "2.1.318"; then
    pass "unknown end date: exit 1, names the CLI version it needs"
else
    fail "unknown: rc=$rc out=$out"
fi

expiry $((NOW - 4 * 3600)) $((NOW + 30 * DAY)) x
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'last read 4 h ago'; then
    pass "a probe that stopped 4 h ago is reported"
else
    fail "stale: rc=$rc out=$out"
fi

rm -f "$WORK/expiry"
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'end date never read'; then
    pass "no probe output at all is reported"
else
    fail "missing: rc=$rc out=$out"
fi

printf 'garbage\n' > "$WORK/expiry"
run_check
if [ "$rc" -eq 1 ] && printf '%s' "$out" | grep -q 'end date unreadable'; then
    pass "a malformed line is reported"
else
    fail "malformed: rc=$rc out=$out"
fi

printf '\n── The probe: what claude auth status says becomes the two files\n'
PROBE="$WORK/probe.sh"
if [ -f "$TPL/remote_control_login_probe.sh.j2" ] \
    && python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TPL/remote_control_login_probe.sh.j2" "$PROBE" \
        workbench_agent_user=builder; then
    # The stub prints $STUB_JSON and exits $STUB_RC, as `claude auth status` does
    # (0 logged in, 1 not: code.claude.com/docs cli-reference).
    make_stub() {
        cat > "$WORK/claude" <<'STUB'
#!/bin/sh
[ "$1 $2" = "auth status" ] || exit 9
printf '%s\n' "$STUB_JSON"
exit "${STUB_RC:-0}"
STUB
        chmod +x "$WORK/claude"
    }
    make_stub
    run_probe() {
        perr=$(STUB_JSON="$1" STUB_RC="${2:-0}" CLAUDE_BIN="$WORK/claude" \
            CLAUDE_RC_STATE_DIR="${STATE:-$WORK/state}" sh "$PROBE" 2>&1)
        prc=$?
        line=$(cat "$WORK/state/login-expiry" 2>/dev/null)
    }

    # The field as a live `claude auth status --json` printed it on 2026-12-12
    # (v2.1.332): an ISO string with milliseconds. 1798951802 is its epoch.
    : > "$WORK/state/login-missing"
    run_probe '{"loggedIn": true, "authMethod": "claude.ai", "loginExpiresAt": "2027-01-03T04:50:02.433Z"}'
    checked=${line%% *}
    rest=${line#* }
    if [ "$prc" -eq 0 ] && [ "$rest" = "1798951802 2027-01-03T04:50:02.433Z" ] \
        && [ $((checked - NOW)) -ge 0 ] && [ $((checked - NOW)) -le 60 ]; then
        pass "logged in: end epoch and ISO recorded, stamped now"
    else
        fail "logged in: prc=$prc line='$line' err=$perr"
    fi
    if [ ! -e "$WORK/state/login-missing" ]; then
        pass "logged in: a stale login-missing marker is removed"
    else
        fail "logged in: login-missing still present"
    fi

    run_probe '{"loggedIn": false, "authMethod": "none"}' 1
    if [ "$prc" -eq 0 ] && [ -e "$WORK/state/login-missing" ] \
        && [ "${line#* }" = "unknown -" ] && printf '%s' "$perr" | grep -q 'claude.ai login missing'; then
        pass "logged out: marker, unknown end, journal line, exit 0"
    else
        fail "logged out: prc=$prc line='$line' err=$perr"
    fi

    run_probe '{"loggedIn": true, "authMethod": "claude.ai"}'
    if [ "$prc" -eq 0 ] && [ ! -e "$WORK/state/login-missing" ] && [ "${line#* }" = "unknown -" ]; then
        pass "no loginExpiresAt (a CLI before 2.1.318): logged in, end unknown"
    else
        fail "no field: prc=$prc line='$line'"
    fi

    run_probe '{"loggedIn": true, "authMethod": "claude.ai", "loginExpiresAt": null}'
    if [ "${line#* }" = "unknown -" ]; then
        pass "loginExpiresAt null: end unknown"
    else
        fail "null: line='$line'"
    fi

    run_probe '{"loggedIn": true, "loginExpiresAt": "next tuesday"}'
    if [ "$prc" -eq 0 ] && [ "${line#* }" = "unknown -" ]; then
        pass "an unparseable date: end unknown, never a wrong number"
    else
        fail "unparseable: prc=$prc line='$line'"
    fi

    rm -f "$WORK/claude"
    run_probe ''
    if [ "$prc" -eq 0 ] && [ -e "$WORK/state/login-missing" ] && [ "${line#* }" = "unknown -" ]; then
        pass "no claude binary: reported as logged out, exit 0"
    else
        fail "no binary: prc=$prc line='$line'"
    fi

    # A path that is a file, not a directory: unwritable even as root (CI).
    # Both ways out: the end-date file (logged in) and the marker (logged out).
    make_stub
    : > "$WORK/notadir"
    STATE="$WORK/notadir"
    run_probe '{"loggedIn": true, "loginExpiresAt": "2027-01-03T04:50:02.433Z"}'
    if [ "$prc" -ne 0 ] && printf '%s' "$perr" | grep -q 'cannot write'; then
        pass "logged in, end date cannot be written: the probe fails (so does its timer unit)"
    else
        fail "unwritable end date: prc=$prc err=$perr"
    fi
    run_probe '{"loggedIn": false}' 1
    if [ "$prc" -ne 0 ]; then
        pass "logged out, marker cannot be written: the probe fails"
    else
        fail "unwritable marker: prc=$prc err=$perr"
    fi
    unset STATE
else
    fail "probe template missing or does not render"
fi

printf '\n── The units: the probe runs before every start and hourly, with no credential\n'
UNIT="$TPL/claude-remote-control.service.j2"
if grep -q '^ExecStartPre=-{{ workbench_login_probe_path }}$' "$UNIT"; then
    pass "ExecStartPre runs the probe, its status ignored"
else
    fail "ExecStartPre does not run the probe with a leading '-'"
fi
if sed -n '/^ExecStartPre=/,/^$/p' "$UNIT" | grep -q 'exit [1-9]'; then
    fail "ExecStartPre can fail the start"
else
    pass "ExecStartPre never blocks the start"
fi
if grep -q '^RuntimeDirectory=claude-remote-control$' "$UNIT" \
    && grep -q '^RuntimeDirectoryPreserve=yes$' "$UNIT"; then
    pass "RuntimeDirectory lines present"
else
    fail "RuntimeDirectory lines missing"
fi

PUNIT="$TPL/claude-login-probe.service.j2"
PTIMER="$TPL/claude-login-probe.timer.j2"
if [ -f "$PUNIT" ] && grep -q '^User={{ workbench_agent_user }}$' "$PUNIT" \
    && grep -q '^ExecStart={{ workbench_login_probe_path }}$' "$PUNIT" \
    && grep -q '^ConditionPathIsDirectory=/run/claude-remote-control$' "$PUNIT"; then
    pass "probe service runs the probe as the agent account, once the runtime dir exists"
else
    fail "probe service missing or wrong"
fi
if [ -f "$PTIMER" ] && grep -q '^OnCalendar={{ workbench_login_probe_oncalendar }}$' "$PTIMER"; then
    pass "probe timer present"
else
    fail "probe timer missing"
fi
if grep -q 'claude-login-probe.timer' "$REPO_ROOT/ansible/roles/services/workbench/tasks/main.yml"; then
    pass "the role enables the timer"
else
    fail "the role never enables claude-login-probe.timer"
fi

for f in "$UNIT" "$PUNIT"; do
    [ -f "$f" ] || continue
    # The explanatory comments name it; only a setting is forbidden.
    if grep -v '^[[:space:]]*#' "$f" | grep -q 'CLAUDE_CODE_OAUTH_TOKEN'; then
        fail "CLAUDE_CODE_OAUTH_TOKEN is set in $(basename "$f")"
    else
        pass "no CLAUDE_CODE_OAUTH_TOKEN set in $(basename "$f")"
    fi
done

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '✅ remote control login: all checks passed\n'
    exit 0
fi
printf '❌ remote control login: %s check(s) failed\n' "$failures"
exit 1
