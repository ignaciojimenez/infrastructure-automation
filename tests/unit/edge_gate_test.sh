#!/bin/sh
# Regression test: check_edge_gate.sh must page when the edge lets a request
# without a client certificate through.
#
# Runs on the laptop: no network. `curl` is stubbed on PATH and answers per
# path from fixtures. The block page fixture is the real Cloudflare body's
# distinguishing line, captured from the live edge on 2026-11-30.
#
#   tests/unit/edge_gate_test.sh
#
# Cases 2-5 are the ones that matter: each is a way the gate can be open. If
# any goes green, the check has become decoration.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SCRIPT="$REPO_ROOT/scripts/services/homeassistant/check_edge_gate.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

printf '\n── check_edge_gate: no certificate, no entry\n'
[ -r "$SCRIPT" ] || { printf '   ✗ cannot read %s\n' "$SCRIPT"; exit 1; }

FIX="$WORK/fix"; BIN="$WORK/bin"
mkdir -p "$FIX" "$BIN"
export FIX

# curl stub: finds -o <file> and the URL, answers from $FIX/<key>.code/.body
# where <key> is the path with / replaced by _, falling back to $FIX/default.*.
cat > "$BIN/curl" <<'STUB'
#!/bin/sh
out=""; url=""
while [ $# -gt 0 ]; do
    case "$1" in
        -o) out="$2"; shift ;;
        -m|-w) shift ;;
        http*) url="$1" ;;
    esac
    shift
done
path="/${url#*://*/}"
[ "$path" = "/$url" ] && path="/"
key=$(printf '%s' "$path" | tr '/' '_')
[ -f "$FIX/$key.code" ] || key=default
[ -n "$out" ] && cat "$FIX/$key.body" > "$out" 2>/dev/null
printf '%s' "$(cat "$FIX/$key.code")"
STUB
chmod +x "$BIN/curl"

BLOCK='<h1 data-translate="block_headline">Sorry, you have been blocked</h1>'
STATE="$WORK/state.count"

reset() { rm -f "$FIX"/*; printf '403' > "$FIX/default.code"; printf '%s' "$BLOCK" > "$FIX/default.body"; }
set_path() { k=$(printf '%s' "$1" | tr '/' '_'); printf '%s' "$2" > "$FIX/$k.code"; printf '%s' "$3" > "$FIX/$k.body"; }
run() { OUT=$(PATH="$BIN:$PATH" EDGE_GATE_STATE_FILE="$STATE" sh "$SCRIPT" "${1-https://ha.example.org}" 2>&1); RC=$?; }
expect() { # expect <rc> <grep pattern> <label>
    if [ "$RC" -eq "$1" ] && printf '%s' "$OUT" | grep -q "$2"; then pass "$3"
    else fail "$3 (rc=$RC, out: $OUT)"; fi
}

# 1. Healthy: every path gets Cloudflare's block page.
reset; rm -f "$STATE"; run
expect 0 '✅ edge gate closed: all 4 paths' "1. all paths refused by Cloudflare -> green"

# 2. The gate is gone: HA itself answers (200 on /, 401 on the API).
reset; printf '200' > "$FIX/default.code"; printf '<html>Home Assistant</html>' > "$FIX/default.body"
set_path /api/ 401 '401: Unauthorized'; run
expect 1 'EDGE GATE OPEN' "2. HA answers without a cert -> page"

# 3. An exception for one path (the PER-135 shape): only the webhook opens.
reset; set_path /api/webhook/edge-gate-canary 200 '{}'; run
expect 1 'EDGE GATE OPEN.*/api/webhook/edge-gate-canary=200' "3. one path exempted -> page, names the path"

# 4. WAF passed it, origin failed behind it (tunnel down): still open.
reset; set_path /auth/token 530 'error code: 1033'; run
expect 1 'EDGE GATE OPEN.*/auth/token=530' "4. 5xx after the WAF -> page"

# 5. A 403 that is not Cloudflare's block page (HA's own ban page, say).
reset; set_path / 403 '403: Forbidden'; run
expect 1 'EDGE GATE OPEN.*403-not-cloudflare-block' "5. 403 without the block page -> page"

# 6. Unreachable: warns twice, pages on the third run, resets on success.
reset; rm -f "$STATE"; printf '000' > "$FIX/default.code"; : > "$FIX/default.body"
run; expect 0 '1/3 before paging' "6a. unreachable run 1 -> no page"
run; expect 0 '2/3 before paging' "6b. unreachable run 2 -> no page"
run; expect 1 'UNKNOWN' "6c. unreachable run 3 -> page as unknown, not as open"
if printf '%s' "$OUT" | grep -q 'EDGE GATE OPEN'; then fail "6c. unreachable must not claim the gate is open"; else pass "6c. unreachable does not claim open"; fi
reset; run; expect 0 '✅' "6d. reachable again -> green"
if [ -f "$STATE" ]; then fail "6d. streak file left behind"; else pass "6d. streak cleared"; fi

# 7. Open beats unreachable: one path open, another unreachable.
reset; rm -f "$STATE"; set_path / 000 ''; set_path /api/ 200 '{}'; run
expect 1 'EDGE GATE OPEN.*/api/=200' "7. open + unreachable -> page as open"

# 8. No URL: refuse to report green.
run ""; expect 1 'usage' "8. missing URL -> fail, never green"

# 9. A trailing slash on the base must not double up into //api/.
reset; run "https://ha.example.org/"; expect 0 '✅' "9. trailing slash tolerated"

# 10. An open result restarts the unreachable streak: two misses, an open run,
#     then a miss must count as 1/3 again, not page as the third in a row.
reset; rm -f "$STATE"; printf '000' > "$FIX/default.code"; : > "$FIX/default.body"
run; run
reset; set_path /api/ 200 '{}'; run
reset; printf '000' > "$FIX/default.code"; : > "$FIX/default.body"; run
expect 0 '1/3 before paging' "10. open run restarts the unreachable streak"

if [ "$failures" -gt 0 ]; then printf '\n   %d failure(s)\n' "$failures"; exit 1; fi
printf '\n   all passed\n'
