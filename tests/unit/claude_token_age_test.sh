#!/bin/sh
# The workbench pages 30 days before the builder's one-year Claude token ends
# (PER-235).
#
#   tests/unit/claude_token_age_test.sh
#
# Renders the check with the role's real lifetime and warning, then runs it
# against issue dates set relative to today. Dates come from python3, which the
# renderer needs anyway, so the test reads the same on macOS and Debian.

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
[ -n "$LIFETIME" ] && [ -n "$WARN" ] && [ -n "$RECORDED" ] || {
    echo "could not read lifetime '$LIFETIME', warn '$WARN' or issued '$RECORDED'"; exit 1; }

python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TPL" "$WORK/check.sh" \
    workbench_anthropic_token_issued="$RECORDED" \
    workbench_token_lifetime_days="$LIFETIME" workbench_token_warn_days="$WARN" || exit 1

ago() { python3 -c 'import datetime,sys; print(datetime.datetime.now(datetime.timezone.utc).date() - datetime.timedelta(int(sys.argv[1])))' "$1"; }
run_check() {
    if [ "$#" -gt 0 ]; then
        out=$(CLAUDE_TOKEN_ISSUED="$1" sh "$WORK/check.sh"); rc=$?
    else
        out=$(sh "$WORK/check.sh"); rc=$?
    fi
}
expect() {  # <case> <rc> <text the output must contain>
    if [ "$rc" = "$2" ] && printf '%s' "$out" | grep -qF -- "$3"; then
        pass "$1"
    else
        fail "$1: rc=$rc, output: $out"
    fi
}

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
