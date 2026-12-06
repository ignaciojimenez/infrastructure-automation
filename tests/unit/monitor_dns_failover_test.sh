#!/bin/sh
# Regression test: monitor_dns_failover.sh, the safety net that makes Unbound on
# opnsense also forward to 1.1.1.1 when all four Mullvad resolvers stop
# answering (PER-217).
#
#   tests/unit/monitor_dns_failover_test.sh            # script under sh
#   dash tests/unit/monitor_dns_failover_test.sh dash  # script under dash
#
# DNS_FAILOVER_TEST_SCRIPT points it at another copy, e.g. the pre-PER-217
# revision, to show which assertions it fails.
#
# Stubs on PATH:
#   drill: answers per address from $WORK/dns_up (one address per line). Any
#          other address fails the way a dead tunnel does.
#   curl:  answers two hosts. hooks.slack.com appends each message to
#          $WORK/slack.<alert|log>. The OPNsense API is served from
#          $WORK/forwards (uuid|enabled|server|description per line), with the
#          endpoints, verbs and reply shapes the script relies on. It refuses a
#          wrong credential with 401, the way the real API does.
# The forwarder list mirrors the firewall's, read 2026-12-06: four Mullvad
# forwarders, one disabled public DoT entry, and the `internal` domain forward.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SCRIPT="${DNS_FAILOVER_TEST_SCRIPT:-$REPO_ROOT/scripts/services/opnsense/monitor_dns_failover.sh}"
SH="${1:-sh}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

printf '\n── monitor_dns_failover.sh (%s)\n' "$SH"
[ -r "$SCRIPT" ] || { printf '   ✗ cannot read %s\n' "$SCRIPT"; exit 1; }

DESC="DNS failover - managed by monitor_dns_failover.sh, keep disabled"
FB_UUID="aaaaaaaa-0000-4000-8000-000000000001"

mkdir -p "$WORK/bin"
cat > "$WORK/bin/drill" <<EOF
#!/bin/sh
echo "\$*" >> "$WORK/drill.log"
if grep -qx "\${1#@}" "$WORK/dns_up" 2>/dev/null; then
    echo ";; ->>HEADER<<- opcode: QUERY, rcode: NOERROR, id: 4242"
    exit 0
fi
echo "Error: error sending query: Could not send or receive, because of network error"
exit 1
EOF

cat > "$WORK/bin/curl" <<EOF
#!/usr/bin/env python3
import json, os, sys, uuid
W = "$WORK"
args, i = sys.argv[1:], 0
method, out, fmt, data, url, conf = "GET", None, "", None, None, ""
while i < len(args):
    a = args[i]
    if a == "-K":
        i += 1; conf = sys.stdin.read() if args[i] == "-" else open(args[i]).read()
    elif a == "-o": i += 1; out = args[i]
    elif a == "-w": i += 1; fmt = args[i]
    elif a == "-X": i += 1; method = args[i]
    elif a in ("-d", "--data-binary"):
        i += 1; data = sys.stdin.read() if args[i] == "@-" else args[i]
    elif a in ("-H", "--max-time"): i += 1
    elif a.startswith("-"): pass
    else: url = a
    i += 1
with open(W + "/curl.log", "a") as f:
    f.write(" ".join(sys.argv[1:]) + "\n")

def reply(code, body):
    if out: open(out, "w").write(body)
    if fmt: sys.stdout.write(fmt.replace("%{http_code}", str(code)))
    sys.exit(0)

if "hooks.slack.com" in url:
    if os.path.exists(W + "/slack_down"): sys.exit(7)
    chan = "alert" if url.endswith("ALERT/HOOK/ID") else "log"
    with open(W + "/slack." + chan, "a") as f:
        f.write(json.loads(data)["text"] + "\n---\n")
    reply(200, "ok")

if os.path.exists(W + "/api_down"): sys.exit(7)
if 'user = "testkey:testsecret"' not in conf:
    reply(401, '{"status":401,"message":"Authentication Failed"}')
path = url.split("://", 1)[1].split("/", 1)[1]
forced = W + "/force." + path.split("/")[2]
if os.path.exists(forced): reply(int(open(forced).read()), "<html>forced</html>")

def load():
    rows = []
    for line in open(W + "/forwards"):
        u, e, s, d = line.rstrip("\n").split("|")
        rows.append({"uuid": u, "enabled": e, "server": s, "description": d, "type": "forward"})
    return rows
def save(rows):
    with open(W + "/forwards", "w") as f:
        for r in rows: f.write("|".join([r["uuid"], r["enabled"], r["server"], r["description"]]) + "\n")

if method == "GET" and path == "api/unbound/settings/search_forward":
    rows = load()
    reply(200, json.dumps({"rows": rows, "rowCount": len(rows), "total": len(rows), "current": 1}))
if method != "POST":
    reply(200, json.dumps({"result": "failed"}))
if path.startswith("api/unbound/settings/toggle_forward/"):
    _, u, e = path.rsplit("/", 2)
    rows = load()
    hit = [r for r in rows if r["uuid"] == u]
    if not hit or os.path.exists(W + "/toggle_noop"):
        reply(200, json.dumps({"result": "failed"}))
    hit[0]["enabled"] = e
    save(rows)
    reply(200, json.dumps({"result": "Enabled" if e == "1" else "Disabled", "changed": True}))
if path == "api/unbound/service/reconfigure":
    open(W + "/reconfigure.log", "a").write("reconfigure\n")
    reply(200, json.dumps({"status": "failed" if os.path.exists(W + "/reconfigure_fails") else "ok"}))
if path == "api/unbound/settings/add_forward":
    d = json.loads(data)["dot"]
    rows = load()
    u = str(uuid.uuid4())
    rows.append({"uuid": u, "enabled": d["enabled"], "server": d["server"], "description": d["description"]})
    save(rows)
    reply(200, json.dumps({"result": "saved", "uuid": u}))
reply(200, json.dumps({"result": "failed"}))
EOF
chmod +x "$WORK/bin/drill" "$WORK/bin/curl"

printf 'key=testkey\nsecret=testsecret\n' > "$WORK/creds"

# reset <fallback-row: present|absent>: a fresh firewall, all tunnels up.
reset() {
    # curl.log is kept: it accumulates every argv for the check at the end.
    rm -f "$WORK"/state* "$WORK"/slack.* "$WORK"/failover.log "$WORK"/reconfigure.log \
        "$WORK"/drill.log "$WORK"/force.* \
        "$WORK/toggle_noop" "$WORK/reconfigure_fails" "$WORK/slack_down" "$WORK/api_down" \
        "$WORK/simulate"
    tunnels_up
    {
        echo "536ede11-4704-4848-8913-af32af414754|1|10.64.0.1|VPN resolver (Mullvad via WireGuard)"
        echo "f5d8c589-a570-4df7-8126-cd108db6481d|1|10.64.0.3|Mullvad DNS via NL3 (wg3)"
        echo "9e1398ee-dd1f-4a86-834e-b8edb651630b|1|10.64.0.7|Mullvad DNS via UK1 (wg7)"
        echo "3d1a02f0-ace4-4159-a583-8b5a0d388cd6|1|10.64.0.11|Mullvad DNS via ES1 (wg11)"
        echo "d29f061e-120d-4c94-a128-df2e073c79de|1|10.30.40.1|internal"
        [ "$1" = present ] && echo "$FB_UUID|0|1.1.1.1|$DESC"
    } > "$WORK/forwards"
    # A recent self-test, so cases that are not about it do not trigger it.
    echo "healthy|0|0|$(date +%s)" > "$WORK/state"
}

tunnels_down() { echo 1.1.1.1 > "$WORK/dns_up"; }
tunnels_up() { printf '%s\n' 10.64.0.1 10.64.0.3 10.64.0.7 10.64.0.11 1.1.1.1 > "$WORK/dns_up"; }

# invoke <state file> <args...>: run the script once. Exit code in RC.
invoke() {
    _state=$1; shift
    RC=0
    PATH="$WORK/bin:$PATH" HOME="$WORK/home" TMPDIR="$WORK" \
    DNS_FAILOVER_STATE="$_state" DNS_FAILOVER_LOG="$WORK/failover.log" \
    DNS_FAILOVER_CREDS="$WORK/creds" DNS_FAILOVER_API="https://127.0.0.1" \
    DNS_FAILOVER_SIMULATE="$WORK/simulate" \
        "$SH" "$SCRIPT" "$@" > "$WORK/out" 2>&1 || RC=$?
}
run() { invoke "$WORK/state" ALERT/HOOK/ID LOG/HOOK/ID; }   # one cron tick
cli() { invoke "$WORK/state" "$1"; }
ticks() { n=$1; while [ "$n" -gt 0 ]; do run; n=$((n - 1)); done; }

fb_enabled() { awk -F'|' -v u="$FB_UUID" '$1 == u {print $2}' "$WORK/forwards"; }
alerts() { cat "$WORK/slack.alert" 2>/dev/null; }
alert_count() {
    if [ -e "$WORK/slack.alert" ]; then grep -c '^---$' "$WORK/slack.alert"; else echo 0; fi
}

# ── 1. The switch fires, and only after three minutes ────────────────────────
reset present
tunnels_down
ticks 2
if [ "$(fb_enabled)" = 0 ] && [ ! -e "$WORK/slack.alert" ]; then
    pass "two minutes down: no switch yet, no alert"
else
    fail "switched or alerted before the threshold (enabled=$(fb_enabled))"
fi
run
if [ "$(fb_enabled)" = 1 ] && [ "$RC" = 0 ]; then
    pass "third minute down: the 1.1.1.1 forwarder is enabled through the API"
else
    fail "third minute down: forwarder enabled=$(fb_enabled), exit $RC: $(cat "$WORK/out")"
fi
if [ -s "$WORK/reconfigure.log" ]; then pass "Unbound reconfigured after the toggle"; else fail "no reconfigure call"; fi
if alerts | grep -q 'DNS FAILOVER ACTIVE'; then
    pass "Slack alert: DNS FAILOVER ACTIVE"
else
    fail "no FAILOVER ACTIVE alert; got: $(alerts)"
fi
if awk -F'|' '$3 ~ /^10\.64\./ && $2 != 1' "$WORK/forwards" | grep -q .; then
    fail "a Mullvad forwarder was disabled; the switch must only ADD the fallback"
else
    pass "the four Mullvad forwarders are untouched"
fi
if grep -q '^failed|' "$WORK/state"; then pass "state is failed"; else fail "state: $(cat "$WORK/state")"; fi

# ── 2. Switching back keeps changes made during the outage ───────────────────
# The GUI changes made mid-outage: NL3's forwarder disabled, a new one added.
awk -F'|' 'BEGIN {OFS = "|"} $3 == "10.64.0.3" {$2 = 0} {print}' "$WORK/forwards" > "$WORK/f.tmp"
mv "$WORK/f.tmp" "$WORK/forwards"
echo "bbbbbbbb-0000-4000-8000-000000000002|1|10.64.0.15|added in the GUI during the outage" >> "$WORK/forwards"
cp "$WORK/forwards" "$WORK/forwards.during"
tunnels_up
ticks 2
if [ "$(fb_enabled)" = 1 ]; then pass "two healthy minutes: still on fallback"; else fail "switched back too early"; fi
run
if [ "$(fb_enabled)" = 0 ] && [ "$RC" = 0 ]; then
    pass "third healthy minute: the 1.1.1.1 forwarder is disabled again"
else
    fail "switch back: enabled=$(fb_enabled), exit $RC: $(cat "$WORK/out")"
fi
if grep -q '^f5d8c589-a570-4df7-8126-cd108db6481d|0|10.64.0.3|' "$WORK/forwards" &&
   grep -q '^bbbbbbbb-0000-4000-8000-000000000002|1|10.64.0.15|' "$WORK/forwards"; then
    pass "the GUI changes made during the outage survive the switch back"
else
    fail "GUI changes lost on switch back: $(cat "$WORK/forwards")"
fi
if [ "$(grep -v "^$FB_UUID|" "$WORK/forwards")" = "$(grep -v "^$FB_UUID|" "$WORK/forwards.during")" ]; then
    pass "switch back touched only its own forwarder"
else
    fail "switch back changed rows it does not own"
fi
if alerts | grep -q 'DNS RECOVERED'; then pass "Slack alert: DNS RECOVERED"; else fail "no RECOVERED alert"; fi

# ── 3. A failed switch reaches Slack, then retries without spamming ──────────
reset present
echo 403 > "$WORK/force.settings"
tunnels_down
ticks 3
if [ "$RC" != 0 ] && alerts | grep -q 'DNS FAILOVER FAILED' && alerts | grep -q 'HTTP 403'; then
    pass "a refused switch (HTTP 403) pages Slack with the reason, exit $RC"
else
    fail "refused switch: exit $RC, alerts: $(alerts)"
fi
run
run
if [ "$(alert_count)" = 1 ] && grep -q 'suppressed' "$WORK/failover.log"; then
    pass "retries every minute; repeat pages suppressed within 30 min"
else
    fail "repeat handling: $(alert_count) alerts"
fi
echo $(( $(date +%s) - 1801 )) > "$WORK/state.alert-switch"
run
if [ "$(alert_count)" = 2 ]; then pass "re-pages after 30 min while still failing"; else fail "no repeat after 30 min ($(alert_count) alerts)"; fi
rm -f "$WORK/force.settings"
run
if [ "$(fb_enabled)" = 1 ] && alerts | grep -q 'DNS FAILOVER ACTIVE'; then
    pass "once the API accepts, the next minute switches"
else
    fail "did not switch after the fault cleared"
fi
if [ ! -e "$WORK/state.alert-switch" ]; then pass "the switch alert topic is closed"; else fail "alert topic left open"; fi

# ── 4. Every way the switch can fail pages ───────────────────────────────────
# fail_case <name> <setup function> <expected text in the alert>
fail_case() {
    reset present
    "$2"
    tunnels_down
    ticks 3
    if [ "$RC" != 0 ] && alerts | grep -q 'DNS FAILOVER FAILED' && alerts | grep -qF -e "$3"; then
        pass "$1 pages: …$3…"
    else
        fail "$1: exit $RC, alerts: $(alerts)"
    fi
    printf 'key=testkey\nsecret=testsecret\n' > "$WORK/creds"
}
no_creds() { rm -f "$WORK/creds"; }
bad_creds() { printf 'key=testkey\nsecret=wrong\n' > "$WORK/creds"; }
gui_down() { touch "$WORK/api_down"; }
login_redirect() { echo 302 > "$WORK/force.settings"; }
not_provisioned() { reset absent; }
toggle_noop() { touch "$WORK/toggle_noop"; }
reconfigure_fails() { touch "$WORK/reconfigure_fails"; }
fail_case "missing credential" no_creds "missing or unreadable"
fail_case "rejected credential" bad_creds "HTTP 401"
fail_case "web GUI not answering" gui_down "curl exit 7"
fail_case "login redirect" login_redirect "HTTP 302"
fail_case "forwarder never provisioned" not_provisioned "--provision"
fail_case "toggle refused in the body" toggle_noop "result='failed'"
fail_case "reconfigure failed" reconfigure_fails "reconfigure answered status='failed'"

# ── 5. WAN outage: no switch to a dead fallback ──────────────────────────────
reset present
: > "$WORK/dns_up"
ticks 3
if [ "$(fb_enabled)" = 0 ] && alerts | grep -q 'DNS CRITICAL'; then
    pass "Mullvad and 1.1.1.1 both dead: no switch, DNS CRITICAL paged"
else
    fail "WAN outage: enabled=$(fb_enabled), alerts: $(alerts)"
fi

# ── 6. One tunnel down is not a failover ─────────────────────────────────────
reset present
printf '%s\n' 10.64.0.11 1.1.1.1 > "$WORK/dns_up"
ticks 5
if [ "$(fb_enabled)" = 0 ] && [ ! -e "$WORK/slack.alert" ]; then
    pass "three of four Mullvad resolvers down: no switch, no alert"
else
    fail "partial outage switched or alerted"
fi

# ── 7. Hourly self-test: proves the switch is armed ──────────────────────────
reset present
echo "healthy|0|24107|vpn" > "$WORK/state"   # the live file, 2026-12-06
run
if [ "$RC" = 0 ] && [ ! -e "$WORK/slack.alert" ] && grep -q '^healthy|0|0|[0-9][0-9]*$' "$WORK/state"; then
    pass "the pre-PER-217 state file migrates; self-test passes quietly"
else
    fail "migration/self-test: exit $RC, state $(cat "$WORK/state"), $(alerts)"
fi
reset present
mv "$WORK/creds" "$WORK/creds.bak"
echo "healthy|0|0|0" > "$WORK/state"
run
if [ "$RC" != 0 ] && alerts | grep -q 'NOT ARMED'; then
    pass "self-test pages NOT ARMED when the API cannot be used"
else
    fail "self-test did not page: exit $RC, $(alerts)"
fi
mv "$WORK/creds.bak" "$WORK/creds"
run
if alerts | grep -q 'armed again'; then pass "self-test sends 'armed again' when it clears"; else fail "no resolve message"; fi
reset present
awk -F'|' -v u="$FB_UUID" 'BEGIN {OFS = "|"} $1 == u {$2 = 1} {print}' "$WORK/forwards" > "$WORK/f.tmp"
mv "$WORK/f.tmp" "$WORK/forwards"
echo "healthy|0|0|0" > "$WORK/state"
run
if [ "$(fb_enabled)" = 0 ] && grep -q 'was enabled while Mullvad was healthy' "$WORK/slack.log"; then
    pass "self-test disables a fallback left enabled while Mullvad is healthy"
else
    fail "leftover enabled fallback: enabled=$(fb_enabled)"
fi

# ── 8. An unexpected crash pages ─────────────────────────────────────────────
reset present
tunnels_down
mkdir "$WORK/state.d"
invoke "$WORK/state.d" ALERT/HOOK/ID LOG/HOOK/ID
if [ "$RC" != 0 ] && alerts | grep -q 'monitor crashed'; then
    pass "a crash (state file unwritable) pages via the EXIT trap, exit $RC"
else
    fail "crash: exit $RC, alerts: $(alerts)"
fi
rmdir "$WORK/state.d"

# ── 9. Slack unreachable: the page is retried next minute ────────────────────
reset present
echo 403 > "$WORK/force.settings"
touch "$WORK/slack_down"
tunnels_down
ticks 3
rm -f "$WORK/slack_down"
run
if [ "$(alert_count)" = 1 ] && alerts | grep -q 'DNS FAILOVER FAILED'; then
    pass "an undelivered page is retried, not suppressed"
else
    fail "undelivered page lost ($(alert_count) alerts)"
fi

# ── 10. One-shot commands ────────────────────────────────────────────────────
reset absent
cli --status
if [ "$RC" = 1 ] && grep -q 'NOT ARMED' "$WORK/out"; then pass "--status: NOT ARMED before provisioning"; else fail "--status: $RC $(cat "$WORK/out")"; fi
cli --provision
if [ "$RC" = 0 ] && grep -q '^created: ' "$WORK/out" &&
   grep -q "|0|1.1.1.1|$DESC\$" "$WORK/forwards"; then
    pass "--provision creates the forwarder, disabled"
else
    fail "--provision: $RC $(cat "$WORK/out")"
fi
if [ ! -e "$WORK/reconfigure.log" ]; then pass "--provision does not reconfigure Unbound"; else fail "--provision reconfigured Unbound"; fi
cli --provision
if [ "$RC" = 0 ] && grep -q '^exists: ' "$WORK/out" && [ "$(grep -c "$DESC" "$WORK/forwards")" = 1 ]; then
    pass "--provision is idempotent"
else
    fail "second --provision: $RC $(cat "$WORK/out")"
fi
touch "$WORK/curl.log"
before=$(wc -l < "$WORK/curl.log")
cli --status
if [ "$RC" = 0 ] && grep -q '^ARMED' "$WORK/out"; then pass "--status: ARMED"; else fail "--status after provision: $RC $(cat "$WORK/out")"; fi
if tail -n +"$((before + 1))" "$WORK/curl.log" | grep -q -e '-X POST'; then
    fail "--status issued a POST"
else
    pass "--status issues only GETs"
fi

# ── 11. The supervised test: simulated outage and abort ──────────────────────
reset present
touch "$WORK/simulate"
ticks 3
if [ "$(fb_enabled)" = 1 ] && alerts | grep -q 'SIMULATED.*DNS FAILOVER ACTIVE'; then
    pass "a fresh simulate flag drives a real switch, labelled SIMULATED"
else
    fail "simulated outage: enabled=$(fb_enabled), alerts: $(alerts)"
fi
cli --switch-back
if [ "$RC" = 0 ] && [ "$(fb_enabled)" = 0 ]; then pass "--switch-back aborts at once"; else fail "--switch-back: $RC $(cat "$WORK/out")"; fi
rm -f "$WORK/simulate"
ticks 3
if grep -q '^healthy|' "$WORK/state" && alerts | grep -q 'DNS RECOVERED'; then
    pass "after an abort the state machine settles back to healthy"
else
    fail "after abort: state $(cat "$WORK/state")"
fi
reset present
touch -t 202001010000 "$WORK/simulate"
ticks 3
if [ "$(fb_enabled)" = 0 ] && [ ! -e "$WORK/slack.alert" ] && grep -q 'older than 60 minutes' "$WORK/failover.log"; then
    pass "a forgotten simulate flag (over an hour old) is ignored"
else
    fail "stale simulate flag acted on: enabled=$(fb_enabled)"
fi

# ── 12. No secret in argv ────────────────────────────────────────────────────
if ! grep -q 'api/unbound' "$WORK/curl.log"; then
    fail "no API call was recorded, so argv was never checked"
elif grep -q 'testsecret' "$WORK/curl.log"; then
    fail "the API secret reached curl's argv"
else
    pass "the API secret never reaches curl's argv"
fi

printf '   %s failure(s)\n' "$failures"
[ "$failures" -eq 0 ]
