#!/bin/sh
# The builder's token probe records what Anthropic answered, and never puts the
# token in a process's arguments (PER-235).
#
#   tests/unit/builder_token_probe_test.sh
#
# curl is a stub here: it answers from a script of HTTP codes and records its
# argv and stdin. The real thing, run on the workbench under dash on
# 2026-12-13 (curl 8.14.1, which takes -H @-): the builder's token gave `ok`;
# an invalid one gave `rejected 401 authentication_error: OAuth access token
# is invalid.`; no route gave `unreachable 000/curl7 000/curl7`. The "has
# expired" wording below is from user reports, not seen live.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TPL="$REPO_ROOT/ansible/roles/services/workbench/templates/builder_token_probe.sh.j2"
WORK=$(mktemp -d)
trap 'chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TPL" "$WORK/probe.sh" \
    builder_run_user=autobuilder \
    builder_token_probe_state_dir=/nonexistent || exit 1

# The stub: one HTTP code per call from $WORK/codes (the last repeats), the
# body from $WORK/body, argv and stdin appended to $WORK/calls. Fixtures are
# written with printf: macOS sh's echo expands the JSON's \n and \".
mkdir -p "$WORK/bin" "$WORK/state"
cat > "$WORK/bin/curl" <<'STUB'
#!/bin/sh
W="${STUB_WORK:?}"
n=$(($(cat "$W/n" 2>/dev/null || echo 0) + 1)); echo "$n" > "$W/n"
code=$(sed -n "${n}p" "$W/codes"); [ -n "$code" ] || code=$(tail -n 1 "$W/codes")
{ echo "ARGV: $*"; echo "STDIN: $(cat)"; } >> "$W/calls"
out=""
while [ "$#" -gt 0 ]; do [ "$1" = "-o" ] && out=$2; shift; done
[ -n "$out" ] && cp "$W/body" "$out"
printf '%s' "$code"
[ "$code" = "000" ] && exit 28
exit 0
STUB
chmod +x "$WORK/bin/curl"

TOKEN="sk-ant-oat01-test-not-a-real-token"
run_probe() {  # <codes, space-separated> [token]
    printf '%s\n' "$1" | tr ' ' '\n' > "$WORK/codes"
    rm -f "$WORK/n" "$WORK/calls" "$WORK/state/probe" 2>/dev/null
    out=$(STUB_WORK="$WORK" PATH="$WORK/bin:$PATH" \
        CLAUDE_CODE_OAUTH_TOKEN="${2-$TOKEN}" \
        TOKEN_PROBE_STATE_DIR="$WORK/state" TOKEN_PROBE_PAUSE=0 \
        sh "$WORK/probe.sh" 2>&1); rc=$?
    line=$(cat "$WORK/state/probe" 2>/dev/null)
    calls=$(cat "$WORK/n" 2>/dev/null || echo 0)
}
expect_line() {  # <case> <pattern the line must match, as a case glob>
    # shellcheck disable=SC2254
    case "$line" in
        $2) pass "$1: $line" ;;
        *) fail "$1: rc=$rc, line: '$line', output: $out" ;;
    esac
}

printf '\n── What Anthropic answered is what the line says\n'
printf '%s\n' '{"data":[]}' > "$WORK/body"
run_probe 200
expect_line "200: ok" "[0-9]* ok"
if [ "$rc" = 0 ] && [ "$calls" = 1 ]; then pass "one call, exit 0"; else fail "rc=$rc calls=$calls"; fi

printf '%s\n' '{"type":"error","error":{"type":"authentication_error","message":"OAuth token has expired. Please obtain a new token or refresh your existing token."},"request_id":"req_x"}' > "$WORK/body"
run_probe 401
expect_line "401: rejected, with the API's own reason" \
    "[0-9]* rejected 401 authentication_error: OAuth token has expired. Please obtain a new token or refresh your existing token."
if [ "$calls" = 1 ]; then pass "a rejection is an answer: no retry"; else fail "401 retried: $calls calls"; fi

printf '%s\n' '{"type":"error","error":{"type":"permission_error","message":"say \"hi\"\n\u0007bell"}}' > "$WORK/body"
run_probe 403
case "$line" in
    *'"'*|*"$(printf '\007')"*) fail "403 detail kept quotes or a control character: $line" ;;
    *" rejected 403 permission_error: say hi bell"*) pass "403: one clean line: $line" ;;
    *) fail "403: $line" ;;
esac

printf '%s\n' 'not json' > "$WORK/body"
run_probe 401
expect_line "401 with no JSON body still says rejected" "[0-9]* rejected 401 *"

printf '\n── No answer about the token is not a verdict on it\n'
printf '%s\n' '' > "$WORK/body"
run_probe "500 500 500"
expect_line "three 500s: unreachable, each attempt listed" "[0-9]* unreachable 500/curl0 500/curl0 500/curl0"
run_probe "000"
expect_line "timeouts: unreachable with curl's exit" "[0-9]* unreachable 000/curl28 000/curl28 000/curl28"
printf '%s\n' '{"data":[]}' > "$WORK/body"
run_probe "529 200"
expect_line "one overload, then 200: ok" "[0-9]* ok"
if [ "$calls" = 2 ]; then pass "retried once"; else fail "calls=$calls"; fi

printf '\n── No token\n'
run_probe 200 ''
expect_line "empty CLAUDE_CODE_OAUTH_TOKEN: missing" "[0-9]* missing"
if [ "$calls" = 0 ]; then pass "no call without a token"; else fail "called $calls times"; fi

printf '\n── The token stays out of argv\n'
run_probe 200
if grep '^ARGV:' "$WORK/calls" | grep -qF "$TOKEN"; then
    fail "the token is in curl's arguments"
else
    pass "not in curl's arguments"
fi
if grep -qxF "STDIN: Authorization: Bearer $TOKEN" "$WORK/calls"; then
    pass "sent as a header on stdin"
else
    fail "header not on stdin: $(cat "$WORK/calls")"
fi
if grep '^ARGV:' "$WORK/calls" | grep -qF -- '-H @-'; then
    pass "curl reads headers from stdin (-H @-)"
else
    fail "no -H @-"
fi

printf '\n── A line it cannot write fails the unit\n'
chmod a-w "$WORK/state"
run_probe 200
if [ "$(id -u)" = 0 ]; then
    pass "skipped as root, which can write anyway"
elif [ "$rc" = 1 ] && printf '%s' "$out" | grep -q "cannot write"; then
    pass "read-only state directory: exit 1, says why"
else
    fail "read-only state directory: rc=$rc, output: $out"
fi
chmod u+w "$WORK/state"

printf '\n'
[ "$failures" -eq 0 ] && { echo "builder_token_probe ok"; exit 0; }
echo "builder_token_probe: $failures failure(s)"
exit 1
