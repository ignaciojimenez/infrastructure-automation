#!/bin/sh
# The workbench pages when Anthropic rejects the builder's Claude token, and 30
# days before its one year ends (PER-235).
#
#   tests/unit/claude_token_age_test.sh
#
# Renders the check with the role's real lifetime, warning and probe age, then
# runs it against probe lines and issue dates set relative to now. Dates come
# from python3, which the renderer needs anyway, so the test reads the same on
# macOS and Debian.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TPL="$REPO_ROOT/ansible/roles/services/workbench/templates/check_claude_token.sh.j2"
DEFAULTS="$REPO_ROOT/ansible/roles/services/workbench/defaults/main.yml"
GROUP_VARS="$REPO_ROOT/ansible/inventory/group_vars/workbench.yml"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

# The values the role deploys, read from where they live, not copied here.
var() { sed -n "s/^$1: *\"\{0,1\}\([^\"]*\)\"\{0,1\} *\$/\1/p" "$2"; }
LIFETIME=$(var workbench_token_lifetime_days "$DEFAULTS")
WARN=$(var workbench_token_warn_days "$DEFAULTS")
RECORDED=$(var workbench_anthropic_token_issued "$GROUP_VARS")
MAX_AGE_H=$(var builder_token_probe_max_age_hours "$DEFAULTS")
[ -n "$LIFETIME" ] && [ -n "$WARN" ] && [ -n "$RECORDED" ] && [ -n "$MAX_AGE_H" ] || {
    echo "could not read lifetime '$LIFETIME', warn '$WARN', issued '$RECORDED' or probe age '$MAX_AGE_H'"; exit 1; }

python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TPL" "$WORK/check.sh" \
    workbench_anthropic_token_issued="$RECORDED" \
    workbench_token_lifetime_days="$LIFETIME" workbench_token_warn_days="$WARN" \
    builder_token_probe_state_dir=/nonexistent builder_token_probe_max_age_hours="$MAX_AGE_H" \
    builder_claude_env_file=/etc/fleet-builder/claude.env || exit 1

# The probe's line; every date case below runs with a fresh "ok".
PROBE="$WORK/probe"
probe_line() {  # <seconds ago> <result...>
    _ago=$1; shift
    printf '%s %s\n' "$(($(date +%s) - _ago))" "$*" > "$PROBE"
}
probe_line 600 ok

ago() { python3 -c 'import datetime,sys; print(datetime.datetime.now(datetime.timezone.utc).date() - datetime.timedelta(int(sys.argv[1])))' "$1"; }
run_check() {
    if [ "$#" -gt 0 ]; then
        out=$(CLAUDE_TOKEN_PROBE="$PROBE" CLAUDE_TOKEN_ISSUED="$1" sh "$WORK/check.sh"); rc=$?
    else
        out=$(CLAUDE_TOKEN_PROBE="$PROBE" sh "$WORK/check.sh"); rc=$?
    fi
}
expect() {  # <case> <rc> <text the output must contain>
    if [ "$rc" = "$2" ] && printf '%s' "$out" | grep -qF -- "$3"; then
        pass "$1"
    else
        fail "$1: rc=$rc, output: $out"
    fi
}

printf '\n── Whether Anthropic accepts it comes first\n'
FINE=$(ago 100)
run_check "$FINE"
expect "accepted 10 min ago, 265 days left: OK, says both" 0 "ends in 265 days; Anthropic accepted it 10 min ago"
probe_line 600 rejected 401 authentication_error: OAuth token has expired.
run_check "$FINE"
expect "rejected with a year to go: pages" 1 "Anthropic rejected the builder's Claude token (HTTP 401 authentication_error: OAuth token has expired.)"
expect "the rejection says how to rotate" 1 "Rotate the builder's Claude token"
probe_line 600 rejected 403 permission_error: nope
run_check "$FINE"
expect "403 pages too" 1 "(HTTP 403 permission_error: nope)"
probe_line 600 unreachable 000/curl28 000/curl28 000/curl28
run_check "$FINE"
expect "unreachable pages, as itself" 1 "could not reach api.anthropic.com to probe its token (000/curl28 000/curl28 000/curl28)"
probe_line 600 missing
run_check "$FINE"
expect "no token pages" 1 "sets no CLAUDE_CODE_OAUTH_TOKEN"
probe_line 600 maybe
run_check "$FINE"
expect "an unknown result pages, never passes" 1 "wrote 'maybe'"
printf 'garbage line\n' > "$PROBE"
run_check "$FINE"
expect "an unreadable line pages" 1 "probe line is unreadable"
: > "$PROBE"
run_check "$FINE"
expect "an empty file pages" 1 "probe line is unreadable"
rm -f "$PROBE"
run_check "$FINE"
expect "no probe file: pages as never probed" 1 "has never been probed"
probe_line $(((MAX_AGE_H + 1) * 3600)) ok
run_check "$FINE"
expect "an ok older than ${MAX_AGE_H} h pages as stale" 1 "last probed $((MAX_AGE_H + 1)) h ago"
probe_line $(((MAX_AGE_H - 1) * 3600)) ok
run_check "$FINE"
expect "an ok $((MAX_AGE_H - 1)) h old still counts" 0 "ends in 265 days"
probe_line 600 ok

printf '\n── The issue'"'"'s forced test: 340 days old pages, 300 days old does not\n'
run_check "$(ago 340)"
expect "issued 340 days ago: pages with 25 days left" 1 "ends in 25 day(s)"
expect "the page says how to rotate" 1 "Rotate the builder's Claude token"
run_check "$(ago 300)"
expect "issued 300 days ago: OK, 65 days left" 0 "ends in 65 days"

printf '\n── The edges of the warning\n'
run_check "$(ago $((LIFETIME - WARN)))"
expect "exactly $WARN days left: pages" 1 "ends in $WARN day(s)"
run_check "$(ago $((LIFETIME - WARN - 1)))"
expect "$((WARN + 1)) days left: OK" 0 "ends in $((WARN + 1)) days"
run_check "$(ago "$LIFETIME")"
expect "the end day itself: expired" 1 "reached its one-year end 0 day(s) ago"
run_check "$(ago $((LIFETIME + 10)))"
expect "10 days past the end: says every attempt fails" 1 "every builder attempt fails"

printf '\n── A date the shell could misread fails loudly, never passes\n'
# 08 and 09 are invalid octal in $(( )): without the zero strip these error out.
run_check 2026-09-08
case "$out" in *"ends in"*|*"one-year end"*) pass "2026-09-08 is read as a date ($out)" ;;
    *) fail "2026-09-08 misread: rc=$rc, output: $out" ;; esac
run_check 2026-09-24
DAYS_0924=$(python3 -c 'import datetime; print((datetime.date(2026,9,24) + datetime.timedelta(365) - datetime.datetime.now(datetime.timezone.utc).date()).days)')
if [ "$DAYS_0924" -gt "$WARN" ]; then
    expect "2026-09-24 gives python's count, $DAYS_0924 days" 0 "ends in $DAYS_0924 days"
else
    expect "2026-09-24 gives python's count, $DAYS_0924 days" 1 "(issued 2026-09-24)"
fi
for bad in '' 2026-9-24 24-09-2026 2026-13-01 2026-00-10 2026-02-00 'soon'; do
    run_check "$bad"
    expect "issue date '$bad' pages as unreadable" 1 "set workbench_anthropic_token_issued"
done

printf '\n── The recorded date, as deployed\n'
# Parsed, whatever it says: this suite gates every builder attempt, so a test
# that failed inside the warning window would block them all. The page is the
# check's job, not CI's.
run_check
case "$out" in
    *"set workbench_anthropic_token_issued"*) fail "the recorded date $RECORDED is unreadable: $out" ;;
    *"(issued $RECORDED)"*) pass "the recorded date $RECORDED renders and runs: $out" ;;
    *) fail "the recorded date $RECORDED: rc=$rc, output: $out" ;;
esac

printf '\n'
[ "$failures" -eq 0 ] && { echo "claude_token_age ok"; exit 0; }
echo "claude_token_age: $failures failure(s)"
exit 1
