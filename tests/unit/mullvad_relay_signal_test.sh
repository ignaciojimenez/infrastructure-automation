#!/bin/sh
# Regression test: mullvad_relay_signal.sh must find the relays the firewall's
# peers use by reading the firewall, report each relay's state changes exactly
# once — to #home-alerts — keep reminders and its own trouble in #home-logging,
# quote Mullvad's own status message, never claim a relay is retired, and never
# fail because a relay is down.
#
# Runs on the laptop — no network. `curl` is stubbed: the firewall's WireGuard
# status and Mullvad's relay list come from fixtures, and each Slack post is
# captured with the channel it hit (the alert and logging webhooks are
# different stub paths).
#
#   tests/unit/mullvad_relay_signal_test.sh        # script under sh
#   dash tests/unit/mullvad_relay_signal_test.sh dash   # script under dash
#
# MULLVAD_SIGNAL_TEST_SCRIPT points it at another copy of the script, e.g. an
# older revision, to show which assertions that revision fails.
#
# The cases that matter most: D, an unreadable input is reported ONCE and does
# not disturb the relay states; E, a post Slack refused is retried, per channel
# (item 40); J, a peer changed in the GUI is followed with no repo change
# (2026-12-06); and K, the API secret never reaches curl's arguments.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SCRIPT="${MULLVAD_SIGNAL_TEST_SCRIPT:-$REPO_ROOT/scripts/services/agent/mullvad_relay_signal.sh}"
SH="${1:-sh}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

printf '\n── mullvad_relay_signal.sh (%s)\n' "$SH"

[ -r "$SCRIPT" ] || { printf '   ✗ cannot read %s\n' "$SCRIPT"; exit 1; }
command -v jq >/dev/null 2>&1 || { printf '   ✗ jq required to run this test\n'; exit 1; }

mkdir -p "$WORK/bin"
S="$WORK/sim"
HOOK_LOG="T000/B000/log"
HOOK_ALERT="T000/B000/alert"
FW_IP="10.30.40.254"
FW_PIN="sha256//pinpinpinpinpinpinpinpinpinpinpinpinpinpinp="
SECRET="s3cr3t-never-in-argv"

# The stub logs its arguments and stdin, answers the firewall from $S/peers.json
# (mode in $S/fw_mode), Mullvad from $S/api.json (mode in $S/api_mode), and
# records Slack posts.
cat > "$WORK/bin/curl" <<EOF
#!/bin/sh
S="$S"
echo "\$*" >> "\$S/argv.log"
out=""; data=""; url=""; wfmt=""; cfg=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        -o) out="\$2"; shift ;;
        -w) wfmt="\$2"; shift ;;
        -K) [ "\$2" = - ] && cfg=\$(cat); shift ;;
        --data) data="\$2"; shift ;;
        -H|-m|-X|--pinnedpubkey) shift ;;
        -*) ;;
        *) url="\$1" ;;
    esac
    shift
done
case "\$url" in
    *hooks.slack.com*)
        case "\$url" in */alert) chan=alert ;; *) chan=log ;; esac
        if [ -e "\$S/slack_fail_\$chan" ]; then echo "curl: (22) 500" >&2; exit 22; fi
        n=\$(ls "\$S/posts" | wc -l | tr -d ' '); n=\$((n + 1))
        printf '%s' "\$data" | jq -r .text > "\$S/posts/\$n"
        echo "\$chan" > "\$S/chans/\$n"
        exit 0 ;;
    https://$FW_IP/api/wireguard/service/show)
        printf '%s' "\$cfg" > "\$S/fw_cfg"
        case "\$(cat "\$S/fw_mode")" in
            down)    echo "curl: (7) Failed to connect" >&2; exit 7 ;;
            pin)     echo "curl: (90) SSL: public key does not match pinned public key" >&2; exit 90 ;;
            403)     printf '{"status":403}' > "\$out"; printf 403; exit 0 ;;
            garbage) printf '<html>login</html>' > "\$out"; printf 200; exit 0 ;;
            *)       cp "\$S/peers.json" "\$out"; printf 200; exit 0 ;;
        esac ;;
esac
case "\$(cat "\$S/api_mode")" in
    down)    echo "curl: (7) Failed to connect" >&2; exit 7 ;;
    garbage) printf '<html>maintenance</html>' > "\$out"; exit 0 ;;
    *)       cp "\$S/api.json" "\$out"; exit 0 ;;
esac
EOF
chmod +x "$WORK/bin/curl"

key() { printf '%043d=' 0 | tr 0 "$1"; }   # a 44-character WireGuard-shaped key
# Relays: hostname ip key
RELAYS="nl-ams-wg-001 185.65.134.1 $(key A)
nl-ams-wg-002 185.65.134.2 $(key B)
nl-ams-wg-101 185.65.134.3 $(key C)
gb-lon-wg-001 141.98.252.1 $(key D)
nl-ams-wg-301 185.65.134.9 $(key E)"
ip_of()  { printf '%s\n' "$RELAYS" | awk -v h="$1" '$1 == h {print $2}'; }
key_of() { printf '%s\n' "$RELAYS" | awk -v h="$1" '$1 == h {print $3}'; }

reset_state() {
    rm -rf "$S"; mkdir -p "$S/posts" "$S/chans" "$S/state"
    printf 'key=sweepkey\nsecret=%s\n' "$SECRET" > "$S/creds"
    : > "$S/keys"; : > "$S/argv.log"
    echo ok > "$S/fw_mode"
    peers wg0=nl-ams-wg-001 wg2=nl-ams-wg-002 wg3=nl-ams-wg-101 wg10=gb-lon-wg-001
}

# peers <wgN=relay[=key]>... — each Mullvad tunnel's peer, pointed at that
# relay's address with its key (or the one given). The road-warrior server's
# peer and an interface row are always there, as on the firewall.
peers() {
    {
        printf '{"total":0,"rowCount":0,"current":1,"rows":['
        printf '{"if":"wg1","type":"interface","public-key":"%s","endpoint":"51820","ifname":"wg1_server"}' "$(key S)"
        printf ',{"if":"wg1","type":"peer","public-key":"%s","endpoint":"192.0.2.7:4500","allowed-ips":"10.30.41.2/32","ifname":"wg1_server","name":"phone"}' "$(key P)"
        for spec in "$@"; do
            d=${spec%%=*}; rest=${spec#*=}; h=${rest%%=*}; k=$(key_of "$h")
            case "$rest" in *=*) k=${rest#*=} ;; esac
            printf ',{"if":"%s","type":"peer","public-key":"%s","endpoint":"%s:51820","allowed-ips":"0.0.0.0/0","ifname":"wg0_mullvad_%s","name":"%s"}' \
                "$d" "$k" "$(ip_of "$h")" "$d" "$h"
        done
        printf ']}'
    } > "$S/peers.json"
}

# api <host=state[=message]>... — anything "unlisted" is left out of the list.
# A relay publishes its own key unless "$S/keys" has a "<host> <key>" line.
api() {
    printf '[{"hostname":"se-got-wg-001","active":true,"pubkey":"%s","ipv4_addr_in":"185.213.154.1","status_messages":[]}]' "$(key Z)" > "$S/api.json"
    for spec in "$@"; do
        h=${spec%%=*}; rest=${spec#*=}; st=${rest%%=*}; msg=""
        case "$rest" in *=*) msg=${rest#*=} ;; esac
        [ "$st" = unlisted ] && continue
        act=false; [ "$st" = active ] && act=true
        k=$(awk -v h="$h" '$1 == h {print $2}' "$S/keys"); [ -n "$k" ] || k=$(key_of "$h")
        jq --arg h "$h" --argjson a "$act" --arg m "$msg" --arg k "$k" --arg ip "$(ip_of "$h")" \
            '. + [{hostname: $h, active: $a, pubkey: $k, ipv4_addr_in: $ip, status_messages: (if $m == "" then [] else [{message: $m, timestamp: "2026-09-13T09:28:08+00:00"}] end)}]' \
            "$S/api.json" > "$S/api.tmp" && mv "$S/api.tmp" "$S/api.json"
    done
    echo ok > "$S/api_mode"
}

# run <now> — as the cron calls it.
run() {
    OUT=$(MULLVAD_SIGNAL_CURL="$WORK/bin/curl" MULLVAD_SIGNAL_NOW="$1" \
          "$SH" "$SCRIPT" "$HOOK_LOG" "$S/creds" "$S/state" "$HOOK_ALERT" "$FW_IP" "$FW_PIN" 2>&1)
    RC=$?
}

posts() { find "$S/posts" -type f | wc -l | tr -d ' '; }
last() { cat "$S/posts/$(posts)" 2>/dev/null; }
last_chan() { cat "$S/chans/$(posts)" 2>/dev/null; }

expect_rc() {
    if [ "$RC" = "$1" ]; then pass "$2 (exit $RC)"; else fail "$2 — expected exit $1, got $RC: $OUT"; fi
}
expect_posts() {
    if [ "$(posts)" = "$1" ]; then pass "$2"; else fail "$2 — expected $1 post(s), got $(posts). Last: $(last) | $OUT"; fi
}
expect_last() {
    if last | grep -qF -- "$1"; then pass "$2"; else fail "$2 — last post lacks: $1 | $(last)"; fi
}
expect_last_not() {
    if last | grep -qF -- "$1"; then fail "$2 — last post unexpectedly contains: $1"; else pass "$2"; fi
}
expect_chan() {
    if [ "$(last_chan)" = "$1" ]; then pass "$2"; else fail "$2 — expected the $1 webhook, last post went to: $(last_chan)"; fi
}

DAY=86400
T0=1789400000

# ── A. First run on a fresh box: ONE summary of what is unhealthy ────────────
reset_state
api nl-ams-wg-001=inactive nl-ams-wg-002=inactive nl-ams-wg-101=unlisted gb-lon-wg-001=active
run $T0
expect_rc 0 "first run with three unhealthy relays"
expect_posts 1 "first run posts one summary, not one message per relay"
expect_chan alert "first-run summary goes to #home-alerts"
expect_last "needs attention" "summary is worded as needing attention"
expect_last "now watching the 4 relays" "watches the four exit peers, not the road-warrior client"
expect_last "3 of them are not healthy" "summary counts the unhealthy ones"
expect_last "nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is INACTIVE" "names the relay with the firewall's instance and interface"
expect_last "185.65.134.3 (wg0_mullvad_wg3, wg3) is not in Mullvad's relay list" "an unlisted relay is named by the address its peer points at"
expect_last "Check: https://mullvad.net/en/servers" "summary says where to check"
expect_last_not "gb-lon-wg-001" "a healthy relay is not in the summary"
expect_last_not "retired" "nothing is claimed retired"

run $((T0 + 3600))
expect_rc 0 "second run, nothing changed"
expect_posts 1 "no repeat post on unchanged state"

# ── B. Changes after a healthy first run: every one to #home-alerts ──────────
reset_state
api nl-ams-wg-001=active nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $T0
expect_posts 0 "healthy first run posts nothing"

api "nl-ams-wg-001=inactive=xTom servers in LAX will be moved." nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $((T0 + 3600))
expect_rc 0 "active -> inactive"
expect_posts 1 "a change posts once"
expect_chan alert "active -> inactive goes to #home-alerts"
expect_last "Mullvad relay nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is INACTIVE — needs attention" "names the relay and says it needs attention"
expect_last "Mullvad says: \"xTom servers in LAX will be moved.\" (2026-09-13T09:28:08+00:00)" "quotes Mullvad's status message and its timestamp"

TB3=$((T0 + 7200))
api "nl-ams-wg-001=inactive=xTom servers in LAX will be moved." nl-ams-wg-002=inactive nl-ams-wg-101=active gb-lon-wg-001=active
run $TB3
expect_posts 2 "second relay going inactive posts"
expect_last "nl-ams-wg-002 (wg0_mullvad_wg2, wg2) is INACTIVE" "names the second relay"
expect_last "Mullvad gives no status message." "says so when Mullvad gives no message"
expect_last_not "nl-ams-wg-001" "does not repeat the relay already reported"

api "nl-ams-wg-001=inactive=xTom servers in LAX will be moved." nl-ams-wg-002=inactive nl-ams-wg-101=unlisted gb-lon-wg-001=active
run $((TB3 + 3600))
expect_posts 3 "relay leaving the list posts"
expect_chan alert "relay leaving the list goes to #home-alerts"
expect_last "185.65.134.3 (wg0_mullvad_wg3, wg3) is not in Mullvad's relay list" "unlisted is its own wording"
expect_last_not "retired" "unlisted is not called retired"

api nl-ams-wg-001=active nl-ams-wg-002=inactive nl-ams-wg-101=unlisted gb-lon-wg-001=active
run $((TB3 + 10800))
expect_rc 0 "inactive -> active"
expect_posts 4 "recovery posts once"
expect_chan alert "recovery goes to #home-alerts"
expect_last "Mullvad relay nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is back: active again" "recovery says the relay is back"

run $((TB3 + 14400))
expect_posts 4 "no repeat post after a recovery"

# ── C. Reminders: #home-logging, 7 days, retirement only as an inference ─────
run $((TB3 + 6 * DAY))
expect_posts 4 "no reminder before 7 days"

run $((TB3 + 7 * DAY))
expect_posts 5 "7-day reminder posts"
expect_chan log "7-day reminder goes to #home-logging, not #home-alerts"
expect_last "Still: Mullvad relay nl-ams-wg-002 (wg0_mullvad_wg2, wg2) is INACTIVE — 7 days" "reminder gives the duration"
expect_last_not "retired" "no retirement wording before 14 days"

run $((TB3 + 7 * DAY + 1800))
expect_posts 5 "reminder is not repeated within the week"

run $((TB3 + 14 * DAY))
expect_posts 6 "14-day reminder posts"
expect_last "may mean the relay has been retired" "from 14 days, says retirement is possible"
expect_last "an inference from how long it has lasted, not something Mullvad states" "and says it is inferred, not stated"

# ── D. Unreadable inputs: #home-logging, once, relay states untouched ────────
reset_state
api nl-ams-wg-001=active nl-ams-wg-002=inactive nl-ams-wg-101=active gb-lon-wg-001=active
run $T0
expect_posts 1 "setup: first run reports the inactive relay"

echo down > "$S/api_mode"
run $((T0 + 3600))
expect_rc 0 "Mullvad down does not fail the run"
expect_posts 2 "Mullvad down is reported"
expect_chan log "an unreadable input goes to #home-logging — it is the signal failing, not a relay"
expect_last "request to Mullvad failed" "says which input"
expect_last "this is the signal failing, not a relay" "does not blame a relay"

run $((T0 + 7200))
expect_posts 2 "an unreadable input is reported once, not every run"
echo garbage > "$S/api_mode"; echo 403 > "$S/fw_mode"
run $((T0 + 10800))
expect_posts 2 "a different failure while already unreadable is not a new report"

echo ok > "$S/api_mode"; echo ok > "$S/fw_mode"
run $((T0 + 14400))
expect_posts 3 "recovery posts"
expect_chan log "recovery goes to #home-logging"
expect_last "can read the firewall's peers and Mullvad's relay list again" "says both inputs are readable again"
expect_last_not "nl-ams-wg-002" "no stale relay change is replayed after the outage"

# Each firewall failure from a healthy state, with the reason it gives.
fw_case() {
    echo ok > "$S/fw_mode"; run "$1"            # healthy again first
    echo "$2" > "$S/fw_mode"; run $(($1 + 60))
    expect_rc 0 "firewall '$2' does not fail the run"
    expect_last "$3" "firewall '$2' names why: $3"
}
T=$((T0 + 20000))
fw_case $T 403 "the API key lacks the privilege 'VPN: WireGuard: Status'"
fw_case $((T + 1000)) pin "the firewall presented a different public key than the one pinned"
fw_case $((T + 2000)) down "request to the firewall failed"
fw_case $((T + 3000)) garbage "the firewall's answer is not its WireGuard status"
echo ok > "$S/fw_mode"; run $((T + 4000))
peers wg1=nl-ams-wg-001
sed 's/"0.0.0.0\/0"/"10.64.0.1\/32"/' "$S/peers.json" > "$S/p" && mv "$S/p" "$S/peers.json"
run $((T + 4060))
expect_last "no WireGuard peer that routes 0.0.0.0/0" "a firewall with no exit peer is a failure, not nothing to watch"
peers wg0=nl-ams-wg-001 wg2=nl-ams-wg-002 wg3=nl-ams-wg-101 wg10=gb-lon-wg-001

# ── E. A post Slack refused is retried, per channel ──────────────────────────
reset_state
api nl-ams-wg-001=active nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $T0
touch "$S/slack_fail_alert"
api nl-ams-wg-001=inactive nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $((T0 + 3600))
expect_rc 0 "a failed Slack post does not fail the run"
expect_posts 0 "nothing delivered while Slack refuses"
if printf '%s' "$OUT" | grep -qF "state not advanced"; then pass "says the state was not advanced"; else fail "no 'state not advanced' in: $OUT"; fi
rm -f "$S/slack_fail_alert"
run $((T0 + 7200))
expect_posts 1 "the undelivered change is retried next run"
expect_chan alert "the retried change still goes to #home-alerts"
expect_last "nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is INACTIVE" "the retried post is the original change"

TE=$((T0 + 7200 + 7 * DAY))
touch "$S/slack_fail_alert"
api nl-ams-wg-001=inactive nl-ams-wg-002=inactive nl-ams-wg-101=active gb-lon-wg-001=active
run $TE
expect_posts 2 "the reminder is delivered although the alert was refused"
expect_chan log "the delivered post is the #home-logging reminder"
expect_last "Still: Mullvad relay nl-ams-wg-001" "that post is nl-ams-wg-001's reminder"
rm -f "$S/slack_fail_alert"
run $((TE + 3600))
expect_posts 3 "the refused change is retried next run"
expect_last "nl-ams-wg-002 (wg0_mullvad_wg2, wg2) is INACTIVE — needs attention" "it is nl-ams-wg-002's change"
run $((TE + 7200))
expect_posts 3 "neither the reminder nor the change is sent twice"

# ── H. A rotated public key: the relay is there, the peer's key is not ───────
# 2026-11-17: es-bcn-wg-101 stayed active while Mullvad rotated its key, and
# ES3's peer, on the old key, never handshook again. Nothing said so.
reset_state
api nl-ams-wg-001=active nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $T0
expect_posts 0 "peers on the published keys: nothing to say"

echo "nl-ams-wg-001 $(key Q)" > "$S/keys"
api nl-ams-wg-001=active nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $((T0 + 3600))
expect_rc 0 "a rotated key does not fail the run"
expect_posts 1 "a rotated key posts once"
expect_chan alert "a rotated key goes to #home-alerts"
expect_last "Mullvad relay nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is on a new public key — needs attention" "found by the peer's address, named by hostname"
expect_last "Mullvad now publishes $(key Q); the peer uses $(key A)" "gives the published key and the peer's"
expect_last_not "nl-ams-wg-002" "a relay whose key still matches is not named"

run $((T0 + 3600 + 14 * DAY))
expect_posts 2 "a standing rotation gets the weekly reminder"
expect_chan log "the reminder goes to #home-logging"
expect_last_not "retired" "a rotated key is never called a retirement"

api nl-ams-wg-001=inactive nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
run $((T0 + 3600 + 15 * DAY))
expect_posts 3 "rotated -> inactive posts"
expect_last "nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is INACTIVE" "an inactive relay is reported as inactive, whatever its key"

api nl-ams-wg-001=active nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active
peers wg0=nl-ams-wg-001="$(key Q)" wg2=nl-ams-wg-002 wg3=nl-ams-wg-101 wg10=gb-lon-wg-001
run $((T0 + 3600 + 16 * DAY))
expect_posts 4 "the peer set to the published key in the GUI: recovery posts"
expect_last "Mullvad relay nl-ams-wg-001 (wg0_mullvad_wg0, wg0) is back: active again" "with nothing changed in the repo"

# ── J. A peer swapped in the GUI is followed, with no repo change ────────────
# 2026-12-06: ES1/ES2 were moved off inactive relays in the GUI; the pinned list
# in group_vars still named the old ones.
reset_state
api nl-ams-wg-001=inactive nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active nl-ams-wg-301=active
run $T0
expect_posts 1 "setup: the inactive relay is reported"
peers wg0=nl-ams-wg-301 wg2=nl-ams-wg-002 wg3=nl-ams-wg-101 wg10=gb-lon-wg-001
run $((T0 + 3600))
expect_rc 0 "after the swap"
expect_posts 1 "swapping away from a dead relay is the fix, not news"
if [ -e "$S/state/mullvad_relays/nl-ams-wg-001" ]; then fail "the old relay is still remembered"; else pass "the relay no peer uses is forgotten"; fi
api nl-ams-wg-001=active nl-ams-wg-002=active nl-ams-wg-101=active gb-lon-wg-001=active nl-ams-wg-301=inactive
run $((T0 + 7200))
expect_posts 2 "the new relay going inactive posts"
expect_last "nl-ams-wg-301 (wg0_mullvad_wg0, wg0) is INACTIVE" "and it is the new relay, not the old one coming back"

# ── K. The API secret never reaches curl's arguments ─────────────────────────
if grep -qF "$SECRET" "$S/argv.log"; then fail "the secret was in curl's argv"; else pass "the secret is never an argument"; fi
if grep -qF "user = \"sweepkey:$SECRET\"" "$S/fw_cfg"; then pass "it reaches curl as a config on stdin"; else fail "curl's stdin config was: $(cat "$S/fw_cfg")"; fi
if grep -qF -- "--pinnedpubkey $FW_PIN" "$S/argv.log"; then pass "the firewall's public key is pinned"; else fail "no pin in: $(grep service/show "$S/argv.log" | head -1)"; fi

# ── G. Usage errors are the only non-zero exit ───────────────────────────────
OUT=$(MULLVAD_SIGNAL_CURL="$WORK/bin/curl" "$SH" "$SCRIPT" "" 2>&1); RC=$?
expect_rc 2 "missing arguments"
OUT=$(MULLVAD_SIGNAL_CURL="$WORK/bin/curl" "$SH" "$SCRIPT" "$HOOK_LOG" "$S/creds" "$S/state" "$HOOK_ALERT" 2>&1); RC=$?
expect_rc 2 "a cron line without the firewall's address and pin"

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '   All checks passed.\n\n'
    exit 0
fi
printf '   %d check(s) failed.\n\n' "$failures"
exit 1
