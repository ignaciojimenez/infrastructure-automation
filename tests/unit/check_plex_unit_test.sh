#!/bin/sh
# Regression test: check_plex.sh asks systemd about the unit the Plex package
# actually ships — plexmediaserver — and self-heals only that.
#
# Runs on the laptop — no container, no fleet, no network. `systemctl`, `sudo`
# and `sleep` are stubbed; the systemctl stub knows exactly one unit,
# plexmediaserver, as on cobra (no `plex` alias), and answers for any other
# name the way real systemd does: `is-active` → 3, `restart` → 5 with
# "Unit <name>.service not found".
#
#   tests/unit/check_plex_unit_test.sh
#
# The bug this pins (2026-12-06 14:00 CET, cobra): the deployed check called
# `systemctl is-active --quiet plex`, which is 3 for an unknown unit, so a
# healthy Plex read as "not running"; the restart then hit
# "Unit plex.service not found" and `set -e` exited 5. Every hourly run paged,
# and a real Plex crash could no longer be told apart from — or repaired by —
# this check.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SCRIPT="$REPO_ROOT/scripts/services/media/check_plex.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

BIN="$WORK/bin"
MW="$WORK/maintenance"
mkdir -p "$BIN" "$MW"

printf '\n── check_plex.sh watches plexmediaserver\n'

# ------------------------------------------------------------------
# Stubs. Every call is appended to $STUB_CALLS so a case can assert what was,
# and was not, restarted. plexmediaserver's state lives in $STUB_STATE; a
# restart brings it up only when $STUB_RESTART_WORKS is 1.
# ------------------------------------------------------------------
cat > "$BIN/systemctl" <<'STUB'
#!/bin/sh
printf 'systemctl %s\n' "$*" >> "$STUB_CALLS"
verb="$1"
shift
[ "${1:-}" = "--quiet" ] && shift
unit="${1:-}"
case "$verb" in
    is-active)
        [ "$unit" = "plexmediaserver" ] || exit 3
        [ "$(cat "$STUB_STATE")" = "active" ] && exit 0
        exit 3
        ;;
    restart)
        if [ "$unit" != "plexmediaserver" ]; then
            echo "Failed to restart $unit.service: Unit $unit.service not found." >&2
            exit 5
        fi
        [ "$STUB_RESTART_WORKS" = "1" ] && echo active > "$STUB_STATE"
        exit 0
        ;;
esac
exit 0
STUB
cat > "$BIN/sudo" <<'STUB'
#!/bin/sh
printf 'sudo %s\n' "$*" >> "$STUB_CALLS"
exec "$@"
STUB
printf '#!/bin/sh\nexit 0\n' > "$BIN/sleep"
chmod +x "$BIN/systemctl" "$BIN/sudo" "$BIN/sleep"
PATH="$BIN:$PATH"
STUB_CALLS="$WORK/calls"
STUB_STATE="$WORK/state"
MAINTENANCE_DIR="$MW"
export PATH STUB_CALLS STUB_STATE MAINTENANCE_DIR

now=$(date +%s)

# run <initial plexmediaserver state> <restart works: 1|0> [marker contents]
run() {
    rm -f "$MW"/* 2>/dev/null
    [ $# -ge 3 ] && printf '%s\n' "$3" > "$MW/plexmediaserver"
    printf '%s\n' "$1" > "$STUB_STATE"
    : > "$STUB_CALLS"
    STUB_RESTART_WORKS="$2" bash "$SCRIPT" > "$WORK/out" 2>&1
    echo $? > "$WORK/rc"
}
rc()        { cat "$WORK/rc"; }
out_has()   { grep -qF -- "$1" "$WORK/out"; }
restarted() { grep -q 'restart' "$STUB_CALLS"; }
show()      { sed 's/^/     | /' "$WORK/out" "$STUB_CALLS" >&2; }

# ------------------------------------------------------------------
# 1. 🔴 THE FAULT. Plex is up under its real unit name. The check must say so,
#    exit 0, and touch nothing.
# ------------------------------------------------------------------
run active 1
if [ "$(rc)" -eq 0 ] && out_has "✅ Plex Media Server is running"; then
    pass "🔴 a running plexmediaserver reads as running, exit 0"
else
    fail "a running plexmediaserver was reported down (rc $(rc))"; show
fi
if ! restarted; then
    pass "🔴 …and nothing is restarted"
else
    fail "a healthy Plex triggered a restart"; show
fi
if ! out_has "not found"; then
    pass "🔴 …and no unit lookup fails"
else
    fail "the check named a unit systemd does not have"; show
fi
if ! grep -Eq 'systemctl (is-active --quiet |restart )plex$' "$STUB_CALLS"; then
    pass "the bare unit name 'plex' is never asked about"
else
    fail "the check still queries the non-existent 'plex' unit"; show
fi

# ------------------------------------------------------------------
# 2. Self-heal kept. plexmediaserver down, no window → restart it, exit 0
#    once it comes back.
# ------------------------------------------------------------------
run inactive 1
if grep -qx 'sudo systemctl restart plexmediaserver' "$STUB_CALLS"; then
    pass "a stopped plexmediaserver is restarted by its real name"
else
    fail "no 'sudo systemctl restart plexmediaserver' for a stopped Plex"; show
fi
if [ "$(rc)" -eq 0 ] && out_has "successfully restarted"; then
    pass "…and a restart that takes exits 0"
else
    fail "a successful restart exited $(rc)"; show
fi

# ------------------------------------------------------------------
# 3. A restart that does not take still fails, exit 1.
# ------------------------------------------------------------------
run inactive 0
if [ "$(rc)" -eq 1 ] && out_has "❌ Failed to restart Plex Media Server"; then
    pass "a restart that does not bring Plex back exits 1"
else
    fail "a failed restart exited $(rc)"; show
fi

# ------------------------------------------------------------------
# 4. Maintenance window kept. Stopped inside an unexpired window → exit 0,
#    no restart.
# ------------------------------------------------------------------
run inactive 1 "$((now + 300)) backup_plex_config pid=123"
if [ "$(rc)" -eq 0 ] && out_has "maintenance window - not restarting"; then
    pass "inside an announced window the check stands down, exit 0"
else
    fail "the maintenance window was not honoured (rc $(rc))"; show
fi
if ! restarted; then
    pass "…and does not restart Plex mid-backup"
else
    fail "Plex was restarted inside a maintenance window"; show
fi

# ------------------------------------------------------------------
# 5. An expired window does not suppress the self-heal.
# ------------------------------------------------------------------
run inactive 1 "$((now - 60)) backup_plex_config pid=123"
if grep -qx 'sudo systemctl restart plexmediaserver' "$STUB_CALLS"; then
    pass "an expired window still gets Plex restarted"
else
    fail "an expired window suppressed the restart"; show
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '✅ check_plex unit name: all checks passed\n'
    exit 0
fi
printf '❌ check_plex unit name: %s check(s) failed\n' "$failures"
exit 1
