#!/bin/sh
# Regression test: check_wg.sh judges the Mullvad tunnels by gateway status,
# group by group, the way OPNsense's failover does: a group that a rule routes
# to pages at once, a single gateway only after 12 hours down.
#
#   tests/unit/check_wg_test.sh            # script under sh
#   dash tests/unit/check_wg_test.sh dash  # script under dash
#
# CHECK_WG_TEST_SCRIPT points it at another copy, e.g. the pre-2026-11-20
# revision, to show which assertions it fails.
#
# pluginctl and wg are stubs on PATH. The config fixture mirrors the firewall's
# real structure read on 2026-11-20 (gateway items, interface map, the NL group's
# five tiers as item..item5, one MVC filter rule per group with only NL's
# enabled) with no keys and no WAN addressing. Each case plants a real incident:
# ES3 dead for three days, US3's monitor not answering while the tunnel
# handshakes, UK3 down 40 minutes and back, the NL group running out of
# members, and ES1/ES2 left without routes by a GUI peer change. A case "held" for N seconds runs once N seconds ago and once now.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
SCRIPT="${CHECK_WG_TEST_SCRIPT:-$REPO_ROOT/scripts/services/opnsense/check_wg.sh}"
SH="${1:-sh}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

printf '\n── check_wg.sh (%s)\n' "$SH"
[ -r "$SCRIPT" ] || { printf '   ✗ cannot read %s\n' "$SCRIPT"; exit 1; }

NOW=$(date +%s)  # the pre-2026-11-20 script reads the real clock, so the fixtures do too
mkdir -p "$WORK/bin"
cat > "$WORK/bin/pluginctl" <<EOF
#!/bin/sh
[ -e "$WORK/pluginctl_fail" ] && { echo "configd: connection refused" >&2; exit 1; }
cat "$WORK/status.json"
EOF
# Answers the three forms real wg(8) is asked: show interfaces, show all
# latest-handshakes, show <if> latest-handshakes.
cat > "$WORK/bin/wg" <<EOF
#!/bin/sh
case "\${2:-}" in
    '') exit 0 ;;
    interfaces) awk '{printf "%s ", \$1} END {print ""}' "$WORK/hs" ;;
    all) cat "$WORK/hs" ;;
    *) awk -v i="\$2" '\$1 == i {print \$2 "\t" \$3}' "$WORK/hs" ;;
esac
EOF
# drill answers per address from $WORK/dns ("<addr> NXDOMAIN|NOERROR|SERVFAIL|hang");
# an address not listed fails the way a dead tunnel does on the firewall
# (captured 2026-11-29 through wg4). Every call is logged to $WORK/drill.log.
cat > "$WORK/bin/drill" <<EOF
#!/bin/sh
echo "\$*" >> "$WORK/drill.log"
mode=\$(awk -v a="\${1#@}" '\$1 == a {print \$2}' "$WORK/dns" 2>/dev/null)
case "\$mode" in
    hang) sleep 5 ;;
    [A-Z]*) echo ";; ->>HEADER<<- opcode: QUERY, rcode: \$mode, id: 6820"; exit 0 ;;
esac
echo "Error: error sending query: Could not send or receive, because of network error"
exit 1
EOF
# route answers "route -n get <ip>" from $WORK/routes ("<ip> <interface>"); an
# address not listed has no route, worded as route(8) words it. configctl logs
# every call and, when $WORK/configctl_fixes exists, puts the good routes back,
# as rc.routing_configure did on the firewall on 2026-12-06.
cat > "$WORK/bin/route" <<EOF
#!/bin/sh
if=\$(awk -v a="\$3" '\$1 == a {print \$2}' "$WORK/routes")
[ -n "\$if" ] || { echo "route: route has not been found"; exit 1; }
printf '   route to: %s\ndestination: %s\n  interface: %s\n      flags: <UP,HOST,DONE,STATIC>\n' "\$3" "\$3" "\$if"
EOF
cat > "$WORK/bin/configctl" <<EOF
#!/bin/sh
echo "\$*" >> "$WORK/configctl.log"
[ -e "$WORK/configctl_fixes" ] && cp "$WORK/routes.good" "$WORK/routes"
echo OK
EOF
chmod +x "$WORK/bin/pluginctl" "$WORK/bin/wg" "$WORK/bin/drill" "$WORK/bin/route" "$WORK/bin/configctl"
: > "$WORK/dns"

# name:optN:wgN:monitor:gateway address (as on the firewall, 2026-11-29)
GWS="NL1:opt8:wg0:198.41.0.4:10.64.0.1 NL2:opt9:wg2:199.9.14.201:10.64.0.2 NL3:opt6:wg3:192.33.4.12:10.64.0.3
ES1:opt10:wg4:199.7.91.13:10.64.0.4 ES2:opt11:wg5:192.203.230.10:10.64.0.5 ES3:opt12:wg6:192.5.5.241:10.64.0.6
US1:opt13:wg7:199.7.83.42:10.64.0.7 US2:opt14:wg8:202.12.27.33:10.64.0.8 US3:opt15:wg9:198.97.190.53:10.64.0.9
UK1:opt16:wg10:192.36.148.17:10.64.0.10 UK2:opt17:wg11:192.58.128.30:10.64.0.11 UK3:opt18:wg12:193.0.14.129:10.64.0.12"

# Every gateway address and monitor routed through its own tunnel, as after
# boot. routes <ip=interface>... overrides some; "<ip>=" removes one.
: > "$WORK/routes.good"
for g in $GWS; do IFS=: read -r n o d m a <<E
$g
E
    printf '%s %s\n%s %s\n' "$a" "$d" "$m" "$d" >> "$WORK/routes.good"
done
routes() {
    cp "$WORK/routes.good" "$WORK/routes"
    for o in "$@"; do
        grep -v "^${o%%=*} " "$WORK/routes" > "$WORK/r"; mv "$WORK/r" "$WORK/routes"
        [ -n "${o#*=}" ] && echo "${o%%=*} ${o#*=}" >> "$WORK/routes"
    done
    : > "$WORK/configctl.log"
}
routes

# config <nl_group_trigger> [group with an enabled rule ... | none]
# Without groups, only Mullvad_failover_nl's rule is enabled, as on the firewall.
config() {
    trigger=$1; shift
    enabled=${*:-Mullvad_failover_nl}
    {
        echo '<opnsense><interfaces><wan><if>vlan0.300</if></wan><opt7><if>wg1</if></opt7>'
        for g in $GWS; do IFS=: read -r n o d m a <<E
$g
E
            echo "<$o><if>$d</if></$o>"
        done
        echo '</interfaces><gateways>'
        for g in $GWS; do IFS=: read -r n o d m a <<E
$g
E
            echo "<gateway_item><name>WG_MULLVAD_GW_$n</name><interface>$o</interface><monitor>$m</monitor><gateway>$a</gateway><disabled>0</disabled></gateway_item>"
        done
        echo '<gateway_item><name>ETH2_WAN_DHCP</name><interface>wan</interface><disabled>0</disabled></gateway_item>'
        echo "<gateway_group><name>Mullvad_failover_nl</name><item2>WG_MULLVAD_GW_NL2</item2><item3>WG_MULLVAD_GW_NL3</item3><item4>WG_MULLVAD_GW_UK3</item4><item5>WG_MULLVAD_GW_ES1</item5><item>WG_MULLVAD_GW_NL1</item><trigger>$trigger</trigger></gateway_group>"
        echo '<gateway_group><name>Mullvad_failover_es</name><item>WG_MULLVAD_GW_ES1</item><trigger>downlosslatency</trigger></gateway_group>'
        # The real US and UK groups carry empty tier slots (item4, item5).
        echo '<gateway_group><name>Mullvad_failover_us</name><item>WG_MULLVAD_GW_US1</item><item2>WG_MULLVAD_GW_US2</item2><item3>WG_MULLVAD_GW_US3</item3><item4/><item5></item5><trigger>downlosslatency</trigger></gateway_group>'
        echo '</gateways><OPNsense><Firewall><Filter><rules>'
        # hifipi's rule routes to the WAN gateway, not a group.
        echo '<rule><enabled>1</enabled><gateway>ETH2_WAN_DHCP</gateway></rule>'
        for grp in Mullvad_failover_nl Mullvad_failover_es Mullvad_failover_us; do
            on=0; for e in $enabled; do [ "$e" = "$grp" ] && on=1; done
            echo "<rule><enabled>$on</enabled><gateway>$grp</gateway></rule>"
        done
        echo '</rules></Filter></Firewall></OPNsense></opnsense>'
    } > "$WORK/config.xml"
}

# status <gw=state>... — every other gateway is "none" (up).
status() {
    {
        printf '{"dpinger":{"ETH2_WAN_DHCP":{"status":"none","monitor":"~"}'
        for g in $GWS; do
            n=${g%%:*}; st=none
            for o in "$@"; do [ "${o%%=*}" = "$n" ] && st=${o#*=}; done
            printf ',"WG_MULLVAD_GW_%s":{"status":"%s","name":"WG_MULLVAD_GW_%s","loss":"0.0 %%"}' "$n" "$st" "$n"
        done
        printf '}}'
    } > "$WORK/status.json"
}

# handshakes <wgN=age|never>... — every other tunnel handshook 30 s ago.
handshakes() {
    : > "$WORK/hs"
    for d in wg0 wg1 wg2 wg3 wg4 wg5 wg6 wg7 wg8 wg9 wg10 wg11 wg12; do
        t=$((NOW - 30))
        for o in "$@"; do
            [ "${o%%=*}" = "$d" ] || continue
            case "${o#*=}" in never) t=0 ;; *) t=$((NOW - ${o#*=})) ;; esac
        done
        printf '%s\tKEY%s=\t%s\n' "$d" "$d" "$t" >> "$WORK/hs"
    done
}

STATEF="$WORK/state.json"
run() {
    OUT=$(PATH="$WORK/bin:$PATH" CHECK_WG_CONFIG="$WORK/config.xml" CHECK_WG_NOW="${1:-$NOW}" \
          CHECK_WG_STATE="$STATEF" "$SH" "$SCRIPT" 2>&1)
    RC=$?
}
# fresh: first sight of the current status. held <secs>: seen since then.
fresh() { rm -f "$STATEF"; run; }
held() { rm -f "$STATEF"; run $((NOW - $1)); run; }

expect_rc() { if [ "$RC" = "$1" ]; then pass "$2 (exit $RC)"; else fail "$2 — expected exit $1, got $RC: $OUT"; fi; }
expect_out() { if printf '%s' "$OUT" | grep -qF -- "$1"; then pass "$2"; else fail "$2 — output lacks: $1 | $OUT"; fi; }
expect_not() { if printf '%s' "$OUT" | grep -qF -- "$1"; then fail "$2 — output unexpectedly has: $1"; else pass "$2"; fi; }

# ── A. All up ────────────────────────────────────────────────────────────────
config downlosslatency; status; handshakes
fresh
expect_rc 0 "every gateway up"
expect_out "OK: 12/12 Mullvad gateways up" "says so and counts them"
expect_out "groups carrying traffic: Mullvad_failover_nl" "and names the group a rule routes to"

# ── B. ES3, 2026-11-17: tunnel dead, one of twelve ───────────────────────────
status ES3=down; handshakes wg6=164689; : > "$WORK/drill.log"
fresh
expect_rc 0 "a gateway just gone down does not warn yet"
expect_out "down under 12 h, not warned yet: WG_MULLVAD_GW_ES3 (0 min)" "but is listed"
expect_not "❌" "and carries no failure mark for the wrapper"
held 43199
expect_rc 0 "nor at 11 h 59 min"
held 43200
expect_rc 1 "one dead tunnel of twelve warns at 12 h"
expect_out "❌ WARNING: WG_MULLVAD_GW_ES3 is down: monitor 192.5.5.241 not answering, for 12 h 0 min" "names the gateway, its monitor and how long"
expect_out "tunnel wg6 last handshook 164689 s ago, so the tunnel itself is dead" "blames the tunnel when the handshake is stale"
expect_out "11/12 Mullvad gateways up" "counts what is left"

status ES3=down; handshakes wg6=never
held 43200
expect_out "tunnel wg6 has not handshaken since boot" "a never-handshaken tunnel is called dead"
if [ -s "$WORK/drill.log" ]; then fail "a dead tunnel was probed: $(cat "$WORK/drill.log")"; else pass "a stale or missing handshake is proof enough: no DNS query"; fi

# ── C. US3, 2026-11-20 and UK3, 2026-11-28: monitor dead, tunnel fine ────────
status US3=down; handshakes; echo "10.64.0.9 NXDOMAIN" > "$WORK/dns"; : > "$WORK/drill.log"
held 43200
expect_rc 1 "a down gateway on a live tunnel still warns"
expect_out "tunnel wg9 carries traffic (Mullvad's resolver 10.64.0.9 answered a fresh query through it), so the monitor is the fault" "proves the monitor at fault when DNS answers through the tunnel"
if grep -q '^@10\.64\.0\.9 check-wg-.*-wg9\.mullvad\.net A$' "$WORK/drill.log"; then pass "asks the gateway's own address, for a name made for this run"; else fail "drill was not asked as expected: $(cat "$WORK/drill.log")"; fi
if [ "$(wc -l < "$WORK/drill.log")" -eq 1 ]; then pass "and only for the warned gateway, not while it was under 12 h"; else fail "drill ran $(wc -l < "$WORK/drill.log") times"; fi
a=$(sed -n 1p "$WORK/drill.log"); run; b=$(sed -n 2p "$WORK/drill.log")
if [ -n "$b" ] && [ "$a" != "$b" ]; then pass "a later run asks a different name, so no cache can answer it"; else fail "the name repeated: [$a] [$b]"; fi
m1=$(printf '%s\n' "$OUT" | grep -F '❌' | sed 's/[0-9][0-9]*/#/g')
case "$m1" in *"the monitor is the fault"*) ;; *) fail "the signature baseline is not a monitor verdict: $m1" ;; esac
echo "10.64.0.9 NOERROR" > "$WORK/dns"; run
m2=$(printf '%s\n' "$OUT" | grep -F '❌' | sed 's/[0-9][0-9]*/#/g')
if [ "$m1" = "$m2" ]; then pass "NOERROR reads like NXDOMAIN, so the signature does not move"; else fail "signature moved: [$m1] vs [$m2]"; fi

echo "10.64.0.9 SERVFAIL" > "$WORK/dns"; held 43200
expect_out "so the monitor is the fault" "any rcode is an answer through the tunnel"

: > "$WORK/dns"; held 43200
expect_rc 1 "a handshaking tunnel that carries nothing warns"
expect_out "tunnel wg9 handshakes (30 s ago) but carries no traffic (Mullvad's resolver 10.64.0.9 did not answer through it), so the relay is the fault" "and blames the relay, not the monitor"

echo "10.64.0.9 hang" > "$WORK/dns"
OUT=$(PATH="$WORK/bin:$PATH" CHECK_WG_CONFIG="$WORK/config.xml" CHECK_WG_NOW="$NOW" CHECK_WG_STATE="$STATEF" \
      CHECK_WG_DNS_TIMEOUT=1 "$SH" "$SCRIPT" 2>&1); RC=$?
expect_out "so the relay is the fault" "a query that hangs past the timeout counts as no answer"

rm -f "$STATEF"; run $((NOW - 43200))
OUT=$(PATH="$WORK/bin:$PATH" CHECK_WG_CONFIG="$WORK/config.xml" CHECK_WG_NOW="$NOW" CHECK_WG_STATE="$STATEF" \
      CHECK_WG_DRILL="$WORK/no-such-drill" "$SH" "$SCRIPT" 2>&1); RC=$?
expect_out "tunnel wg9 still handshakes (30 s ago), so the monitor is the likelier fault" "without drill it falls back to the handshake's guess"
: > "$WORK/dns"

# ── C2. The pages of 2026-11-21 to -24: down for minutes, back on their own ──
status UK3=down; handshakes wg12=746
held 2400
expect_rc 0 "UK3 down 40 minutes (2026-11-22) does not warn"
expect_out "not warned yet: WG_MULLVAD_GW_UK3 (40 min)" "and says how long it has been down"
status; run
expect_rc 0 "UK3 back up"
if grep -q UK3 "$STATEF"; then fail "UK3's down time survived it coming back up"; else pass "coming back up clears its timer"; fi
status UK3=down; run $((NOW + 43200))
expect_rc 0 "down again 12 h later starts a new timer, it does not add up"

# ── C3. The timer's own state ────────────────────────────────────────────────
status ES3=down; handshakes; printf 'not json' > "$STATEF"; run
expect_rc 0 "an unreadable state file restarts the timers"
expect_out "was unreadable, so the down timers restarted" "and says so"
run $((NOW + 43200))
expect_rc 1 "and the rewritten state counts from there"

: > "$WORK/afile"; STATEF="$WORK/afile/state.json"; status; run
expect_rc 1 "a state file that cannot be written warns even with every gateway up"
expect_out "❌ WARNING: cannot record when gateways went down" "because a down gateway could then never warn"
STATEF="$WORK/state.json"

# ── D. The NL group running out ──────────────────────────────────────────────
status NL1=down NL2=down NL3=down; handshakes
fresh
expect_rc 0 "NL1-3 down with UK3 and ES1 left: not critical, and not 12 h yet"
expect_not "CRITICAL" "a group with a usable member is not exhausted"

status NL1=down NL2=down NL3=down UK3=down ES1=down
fresh
expect_rc 2 "all five NL tiers down is critical at once"
expect_out "❌ CRITICAL: gateway group Mullvad_failover_nl has no usable member" "names the exhausted group"
expect_out "WG_MULLVAD_GW_NL1, WG_MULLVAD_GW_NL2, WG_MULLVAD_GW_NL3, WG_MULLVAD_GW_UK3, WG_MULLVAD_GW_ES1" "lists its members in tier order"
expect_out "failover has no gateway left for the traffic routed to it" "says what that means"
expect_not "unencrypted" "and does not claim the WAN fallback the 26.7.9 source contradicts"
expect_not "Mullvad_failover_es has no usable member" "ES1 down empties the ES group, but no enabled rule uses it"

# ES1 down also empties the ES group, so the exit code cannot tell these apart:
# judge the NL group's own line.
status NL1=down NL2=down NL3=down ES1=down UK3=loss
fresh
expect_out "gateway group Mullvad_failover_nl has no usable member" "last member in a loss alarm counts as unusable under downlosslatency"

config down; fresh
expect_not "gateway group Mullvad_failover_nl has no usable member" "the same loss alarm under trigger 'down' leaves the member usable"
config downlosslatency

status US1=down US2=down US3=down
fresh
expect_rc 0 "the standby US group running out is not critical while no rule uses it"
held 43200
expect_rc 1 "its members warn like any gateway after 12 h"
expect_out "❌ WARNING: WG_MULLVAD_GW_US2 is down" "each by name"

config downlosslatency Mullvad_failover_nl Mullvad_failover_us; fresh
expect_rc 2 "with its rule enabled, US1-3 down is critical at once"
expect_out "gateway group Mullvad_failover_us has no usable member (WG_MULLVAD_GW_US1, WG_MULLVAD_GW_US2, WG_MULLVAD_GW_US3)" "and lists only the real members, not the empty tier slots"

config downlosslatency none; status; fresh
expect_rc 1 "no enabled rule routing to any group warns"
expect_out "no enabled firewall rule routes to a gateway group" "so a moved or disabled rule is not silent"
expect_out "groups carrying traffic: none" "and the summary says none"
config downlosslatency

# ── E. Alarms that failover handles are not warnings ─────────────────────────
status ES2=loss US1=delay; handshakes
fresh
expect_rc 0 "loss/delay alarms alone stay OK"
expect_out "in loss/delay alarm: WG_MULLVAD_GW_ES2 (loss), WG_MULLVAD_GW_US1 (delay)" "but are mentioned"

# ── F. A gateway dpinger does not know is not silently healthy ───────────────
status; sed 's/,"WG_MULLVAD_GW_UK2":{[^}]*}//' "$WORK/status.json" > "$WORK/s" && mv "$WORK/s" "$WORK/status.json"
held 43200
expect_rc 1 "a gateway missing from dpinger for 12 h warns"
expect_out "WG_MULLVAD_GW_UK2 has no gateway status" "and names it"

# ── G. Cannot judge: never OK ────────────────────────────────────────────────
status; touch "$WORK/pluginctl_fail"
run
expect_rc 2 "pluginctl failing is critical"
expect_out "cannot read gateway status" "and says why"
rm -f "$WORK/pluginctl_fail"

printf 'not json' > "$WORK/status.json"
run
expect_rc 2 "unparseable status is critical"

status; printf '<opnsense/>' > "$WORK/config.xml"
run
expect_rc 2 "a config with no WireGuard gateways is critical"
config downlosslatency

# ── I. ES1/ES2, 2026-12-06: a GUI peer change left them without routes ───────
# Both tunnels handshook; their addresses and monitors left by the WAN, so the
# monitors read 100 % loss and the DNS query, also out the WAN, blamed the relay.
config downlosslatency; handshakes
routes 199.7.91.13=vlan0.300 192.203.230.10=vlan0.300 10.64.0.4= 10.64.0.5=
status ES1=down ES2=down; touch "$WORK/configctl_fixes"; : > "$WORK/drill.log"
printf '{"WG_MULLVAD_GW_ES1": %s, "WG_MULLVAD_GW_ES2": %s}' $((NOW - 43200)) $((NOW - 43200)) > "$STATEF"
run
expect_rc 0 "missing routes put back by re-applying routing: no warning"
expect_out "ACTIONS TAKEN: re-applied routing (configctl interface routes configure)" "says what it did, in the words the wrapper posts"
expect_out "WG_MULLVAD_GW_ES1: address 10.64.0.4 leaves by no route, not wg4, monitor 199.7.91.13 leaves by vlan0.300, not wg4" "names each route that was wrong and where it went"
expect_out "WG_MULLVAD_GW_ES2 (12 h 0 min, routes re-applied this run)" "a gateway down 12 h is not judged in the run that fixed its routes"
if [ "$(grep -c 'interface routes configure' "$WORK/configctl.log")" -eq 1 ]; then pass "routing re-applied once, not once per gateway"; else fail "configctl calls: $(cat "$WORK/configctl.log")"; fi
if [ -s "$WORK/drill.log" ]; then fail "a fixed gateway was probed out the WAN: $(cat "$WORK/drill.log")"; else pass "no DNS verdict on a tunnel whose routes were just fixed"; fi
status; : > "$WORK/configctl.log"; run
expect_rc 0 "next run, dpinger up again"
expect_not "ACTIONS TAKEN" "routes in place: nothing to do"
if [ -s "$WORK/configctl.log" ]; then fail "re-applied routing with nothing wrong: $(cat "$WORK/configctl.log")"; else pass "routing is not re-applied when every route is in place"; fi

routes 199.7.91.13=vlan0.300; rm -f "$WORK/configctl_fixes"; status; fresh
expect_rc 1 "a route that re-applying does not fix warns at once"
expect_out "❌ WARNING: WG_MULLVAD_GW_ES1: monitor 199.7.91.13 leaves by vlan0.300, not wg4, still after re-applying routing (configctl said: OK)" "names the route and what configctl said"
expect_not "ACTIONS TAKEN" "and claims no fix"

routes; rm -f "$STATEF"
OUT=$(PATH="$WORK/bin:$PATH" CHECK_WG_CONFIG="$WORK/config.xml" CHECK_WG_NOW="$NOW" CHECK_WG_STATE="$STATEF" \
      CHECK_WG_ROUTE="$WORK/no-such-route" "$SH" "$SCRIPT" 2>&1); RC=$?
expect_rc 1 "route(8) that cannot run warns"
expect_out "cannot run route(8)" "rather than passing unchecked"

# ── H. The wrapper's signature does not move with handshake ages ─────────────
mask() { printf '%s\n' "$1" | grep -F '❌' | sed 's/[0-9][0-9]*/#/g'; }
status ES3=down; handshakes wg6=164689; held 43200; a=$(mask "$OUT")
handshakes wg6=165289; run $((NOW + 600)); b=$(mask "$OUT")
if [ -n "$a" ] && [ "$a" = "$b" ]; then pass "an unchanged failure ten minutes later hashes the same"; else fail "signature moved: [$a] vs [$b]"; fi
status ES3=down US3=down; run $((NOW + 1200)); c=$(mask "$OUT")
if [ "$a" = "$c" ]; then pass "a second gateway down but not yet 12 h leaves the signature alone"; else fail "a gateway not yet warned moved the signature"; fi
held 43200; d=$(mask "$OUT")
if [ "$a" != "$d" ]; then pass "a second gateway warning changes the signature"; else fail "a new warning did not change the signature"; fi

printf '\n'
if [ "$failures" -eq 0 ]; then printf '   All checks passed.\n\n'; exit 0; fi
printf '   %d check(s) failed.\n\n' "$failures"
exit 1
