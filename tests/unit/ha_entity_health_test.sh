#!/bin/sh
# Regression test: the HA entity-health check must fire on a real outage and
# stay quiet through a restart.
#
# Runs on the laptop — no container, no Home Assistant, no network. The
# template's embedded Python is extracted and fed hand-written /api/states
# responses and hand-written state files.
#
#   tests/unit/ha_entity_health_test.sh
#
# The bug this exists for (2026-08-17 → 08-22, docs/TODO.md item 15): two Eve
# door sensors sat `unavailable` for five days while every check on the fleet
# reported green. The check written to catch that has two failure modes of its
# own, and both are tested here rather than assumed:
#
#   * it does not fire when it should — the outage stays silent all over again;
#   * it fires on every HA restart — so it gets muted, which is the same
#     five-day silence by a different route.
#
# Every "quiet" assertion below is paired with a "loud" one on the same input
# shape, because a check that is quiet for the wrong reason looks identical to
# a check that is working.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TEMPLATE="$REPO_ROOT/scripts/services/homeassistant/check_ha_entities.sh.j2"
RENDERER="$REPO_ROOT/tests/lib/render_j2.py"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

printf '\n── Home Assistant entity health\n'

[ -f "$TEMPLATE" ] || { printf '   ✗ template not found: %s\n' "$TEMPLATE"; exit 1; }

# ------------------------------------------------------------------
# 0. The template must render and be valid shell.
#    This is what keeps the Python-level tests below honest: they exercise the
#    logic, and this exercises the file that actually ships.
# ------------------------------------------------------------------
if python3 "$RENDERER" "$TEMPLATE" "$WORK/check.sh" \
        homeassistant_config_dir=/home/tester/homeassistant \
        ha_entity_health_state_file=/home/tester/.log/ha_entities.json \
        ha_entity_health_grace_seconds=900 \
        ha_entity_health_allowlist='automation.tado_stale_*,sensor.dead_thing' \
        2>"$WORK/render.err"; then
    pass "template renders with no unhandled Jinja"
else
    fail "template did not render: $(cat "$WORK/render.err")"
fi

if [ -f "$WORK/check.sh" ] && sh -n "$WORK/check.sh" 2>"$WORK/shn.err"; then
    pass "rendered script is valid POSIX shell (sh -n)"
else
    fail "rendered script is not valid shell: $(cat "$WORK/shn.err" 2>/dev/null)"
fi

# The allowlist loop must actually have emitted both patterns, not silently
# expanded to nothing — an empty allowlist still renders and still passes sh -n.
if grep -q 'automation.tado_stale_\*' "$WORK/check.sh" 2>/dev/null &&
   grep -q 'sensor.dead_thing' "$WORK/check.sh" 2>/dev/null; then
    pass "allowlist patterns reached the rendered script"
else
    fail "allowlist patterns missing from the rendered script"
fi

# The device query is Home Assistant Jinja inside an Ansible template. It must
# reach the script verbatim and be a JSON body HA can parse.
if [ -f "$WORK/check.sh" ] && python3 - "$WORK/check.sh" <<'PY'
import json, re, sys
src = open(sys.argv[1]).read()
m = re.search(r"^DEVICE_QUERY='(.*)'$", src, re.M)
t = json.loads(m.group(1))["template"]
assert "{% for s in states %}" in t and "device_id(s.entity_id)" in t, t
assert '{{ device_attr(d, "name_by_user") or "" }}' in t, t
assert t.count("\t") == 2 and t.count("\n") == 1, repr(t)
PY
then
    pass "device query reaches the script verbatim as a valid JSON body"
else
    fail "device query is missing, rendered by Ansible, or not valid JSON"
fi

# ------------------------------------------------------------------
# Extract the Python block for behavioural testing.
# ------------------------------------------------------------------
python3 - "$TEMPLATE" "$WORK/check.py" <<'PY'
import re, sys
src = open(sys.argv[1]).read()
blocks = re.findall(r"<<'PYEOF'\n(.*?)\nPYEOF", src, re.S)
if len(blocks) != 1:
    sys.exit("expected exactly one PYEOF block, found %d" % len(blocks))
open(sys.argv[2], "w").write(blocks[0])
PY
[ -s "$WORK/check.py" ] || { printf '   ✗ could not extract the Python block\n'; exit 1; }

GRACE=900
ALLOW=""
STATELESS=""
OVERRIDES=""
RC=0
OUT=""

# states <file> <entity=state> ...
states() {
    _f="$1"; shift
    python3 - "$_f" "$@" <<'PY'
import json, sys
out = []
for arg in sys.argv[2:]:
    eid, st = arg.split("=", 1)
    out.append({"entity_id": eid, "state": st, "attributes": {}})
json.dump(out, open(sys.argv[1], "w"))
PY
}

# state <file> <entity:age_seconds> ...   (age = how long it has been bad)
state() {
    _f="$1"; shift
    python3 - "$_f" "$@" <<'PY'
import json, sys, time
now = int(time.time())
ents = {}
for arg in sys.argv[2:]:
    eid, age = arg.rsplit(":", 1)
    ents[eid] = now - int(age)
json.dump({"version": 1, "entities": ents, "api_down_since": None},
          open(sys.argv[1], "w"))
PY
}

# api_down_state <file> <age_seconds>
api_down_state() {
    python3 - "$1" "$2" <<'PY'
import json, sys, time
json.dump({"version": 1, "entities": {"binary_sensor.keeper": int(time.time()) - 7200},
           "api_down_since": int(time.time()) - int(sys.argv[2])},
          open(sys.argv[1], "w"))
PY
}

# run <state_file> <mode> <api_ok> <http> <states_file>
# DEVCODE/DEVFILE: the /api/template device lookup ("-" = not asked).
DEVCODE="-"
DEVFILE=""

run() {
    OUT=$(HA_ALLOWLIST="$ALLOW" HA_STATELESS_DOMAINS="$STATELESS" HA_GRACE_OVERRIDES="$OVERRIDES" python3 "$WORK/check.py" \
          "$1" "$GRACE" "$2" "$3" "$4" "$5" "$DEVCODE" "$DEVFILE" 2>&1)
    RC=$?
}

expect_rc() {
    if [ "$RC" = "$1" ]; then
        pass "$2 (exit $RC)"
    else
        fail "$2 — expected exit $1, got $RC"
        printf '     | %s\n' "$OUT"
    fi
}

expect_out() {
    if printf '%s' "$OUT" | grep -qF -- "$1"; then
        pass "$2"
    else
        fail "$2 — output missing: $1"
        printf '     | %s\n' "$OUT"
    fi
}

expect_no_out() {
    if printf '%s' "$OUT" | grep -qF -- "$1"; then
        fail "$2 — output unexpectedly contains: $1"
        printf '     | %s\n' "$OUT"
    else
        pass "$2"
    fi
}

printf '\n   ── the outage itself\n'

# ------------------------------------------------------------------
# 1. The five-day outage, replayed. Two door sensors bad well beyond grace.
# ------------------------------------------------------------------
states "$WORK/s1.json" \
    binary_sensor.front_door=unavailable \
    binary_sensor.back_door=unavailable \
    sensor.temperature=21.5 \
    light.kitchen=on
state "$WORK/st1.json" binary_sensor.front_door:432000 binary_sensor.back_door:432000
run "$WORK/st1.json" check 1 200 "$WORK/s1.json"
expect_rc 2 "two sensors down five days page, and the count is the exit status"
expect_out "binary_sensor.front_door" "the failing entity is named"
expect_out "binary_sensor.back_door" "the second failing entity is named"
expect_out "❌" "marked with ❌ so the wrapper's failure signature sees it"

# ------------------------------------------------------------------
# 2. Same entities, first sighting. Must be silent — this is the grace window
#    doing its job, not the check failing to notice.
# ------------------------------------------------------------------
rm -f "$WORK/st2.json"
run "$WORK/st2.json" check 1 200 "$WORK/s1.json"
expect_rc 0 "a just-noticed outage waits out the grace window"
expect_out "inside grace" "and says so rather than claiming health"

# ...and the very same state file, once the clock has run, must page. Without
# this the assertion above is satisfied by a check that can never fire at all.
python3 - "$WORK/st2.json" <<'PY'
import json, sys, time
d = json.load(open(sys.argv[1]))
d["entities"] = {k: int(time.time()) - 3600 for k in d["entities"]}
json.dump(d, open(sys.argv[1], "w"))
PY
run "$WORK/st2.json" check 1 200 "$WORK/s1.json"
expect_rc 2 "the same entities page once the grace window has passed"

printf '\n   ── the restart that must not page\n'

# ------------------------------------------------------------------
# 3. An HA restart flips EVERY entity through unavailable at once. On a fresh
#    sighting this must be silent. This is the property that decides whether
#    the check survives contact with a deploy or gets muted.
# ------------------------------------------------------------------
python3 - "$WORK/s3.json" <<'PY'
import json, sys
json.dump([{"entity_id": "sensor.e%03d" % i, "state": "unavailable", "attributes": {}}
           for i in range(200)], open(sys.argv[1], "w"))
PY
rm -f "$WORK/st3.json"
run "$WORK/st3.json" check 1 200 "$WORK/s3.json"
expect_rc 0 "200 entities flipping at once during a restart does not page"

# ...but an HA that is still broken an hour later must page. A restart is
# quiet; a restart that never finished is not.
# The split is the point: state() takes one entity:age pair per argument, and
# 200 of them are generated rather than typed. Quoting would pass all 200 as a
# single argument and rsplit(":") would then build one nonsense entity.
# shellcheck disable=SC2046
state "$WORK/st3b.json" $(python3 -c 'print(" ".join("sensor.e%03d:3600" % i for i in range(200)))')
run "$WORK/st3b.json" check 1 200 "$WORK/s3.json"
if [ "$RC" -gt 0 ]; then
    pass "the same 200 entities page once they outlive the grace window (exit $RC)"
else
    fail "200 entities down for an hour did not page"
fi

printf '\n   ── the allowlist\n'

# ------------------------------------------------------------------
# 4. Known-stale entities are excused; everything else still pages.
# ------------------------------------------------------------------
states "$WORK/s4.json" \
    automation.tado_stale_one=unavailable \
    automation.tado_stale_two=unavailable \
    binary_sensor.front_door=unavailable
state "$WORK/st4.json" \
    automation.tado_stale_one:432000 \
    automation.tado_stale_two:432000 \
    binary_sensor.front_door:432000
ALLOW="automation.tado_stale_*"
run "$WORK/st4.json" check 1 200 "$WORK/s4.json"
expect_rc 1 "allowlisted entities are excused, the real fault still pages"
expect_out "binary_sensor.front_door" "the non-allowlisted entity is still named"
expect_no_out "❌ automation.tado_stale_one" "the allowlisted entity does not page"

# The allowlist must not be a blanket. A pattern that matches nothing must not
# quietly excuse anything.
ALLOW="automation.nothing_matches_*"
run "$WORK/st4.json" check 1 200 "$WORK/s4.json"
expect_rc 3 "a non-matching allowlist excuses nothing"
ALLOW=""

# The real allowlist, read from group_vars, not a hand-copied one: PER-202's
# Plex client must stop paging, and nothing else may start being excused.
ALLOW=$(awk '/^ha_entity_health_allowlist:/ { f = 1; next }
             f && /^[^ #]/ { exit }
             f && /^  - / { sub(/^  - "?/, ""); sub(/"?[[:space:]]*$/, ""); print }' \
        "$REPO_ROOT/ansible/inventory/group_vars/homeassistant.yml")
if printf '%s\n' "$ALLOW" | grep -qxF 'media_player.cobi_tv*'; then
    pass "the real allowlist was read from group_vars"
else
    fail "could not read ha_entity_health_allowlist from group_vars: $ALLOW"
fi
states "$WORK/s4p.json" \
    media_player.living_room_plex_plex_for_android_tv_beyondtv=unavailable \
    media_player.plex_plex_for_ios_iphone=unavailable \
    media_player.cobi_tv=unavailable \
    media_player.bathroom_2=unavailable \
    sensor.living_room_plex_plex_for_android_tv_beyondtv=unavailable \
    media_player.plexamp_kitchen=unavailable
state "$WORK/st4p.json" \
    media_player.living_room_plex_plex_for_android_tv_beyondtv:46800 \
    media_player.plex_plex_for_ios_iphone:46800 \
    media_player.cobi_tv:46800 \
    media_player.bathroom_2:46800 \
    sensor.living_room_plex_plex_for_android_tv_beyondtv:46800 \
    media_player.plexamp_kitchen:46800
run "$WORK/st4p.json" check 1 200 "$WORK/s4p.json"
expect_rc 3 "with the real allowlist, exactly the three non-client entities page"
expect_no_out "❌ media_player.living_room_plex_plex_for_android_tv_beyondtv" "PER-202: the TV's Plex client no longer pages"
expect_no_out "❌ media_player.plex_plex_for_ios_iphone" "a Plex client without an area prefix is excused too"
expect_no_out "❌ media_player.cobi_tv" "the TV itself stays excused"
expect_out "❌ media_player.bathroom_2" "a non-Plex media_player still pages"
expect_out "❌ sensor.living_room_plex_plex_for_android_tv_beyondtv" "the pattern is bound to media_player, not to the name"
expect_out "❌ media_player.plexamp_kitchen" "a media_player merely named plex-something still pages"
ALLOW=""

printf '\n   ── stateless domains\n'

# ------------------------------------------------------------------
# 4b. A button has no state until pressed, so `unknown` is its resting
#     condition, not a fault. Measured on dockassist 2026-08-25: 27 of 296
#     entities were exactly this. Excluding them by DOMAIN — never by a list of
#     ids — is what stops the 28th button from paging the day it is added.
#
#     Both directions are asserted. Excusing `unknown` is only safe if
#     `unavailable` on the very same entity still pages, because that means the
#     device behind the button is genuinely gone.
# ------------------------------------------------------------------
states "$WORK/s4b.json" \
    button.shelly_restart=unknown \
    notify.mobile_app=unknown \
    sensor.real_thing=unknown
state "$WORK/st4b.json" \
    button.shelly_restart:432000 \
    notify.mobile_app:432000 \
    sensor.real_thing:432000
STATELESS="button
notify"
run "$WORK/st4b.json" check 1 200 "$WORK/s4b.json"
expect_rc 1 "a stateless-domain 'unknown' is not a fault; a real sensor's still is"
expect_out "sensor.real_thing" "the non-stateless entity still pages"
expect_no_out "❌ button.shelly_restart" "the button does not page for being unknown"
expect_no_out "❌ notify.mobile_app" "nor does the notify service"

# ...but the same button going UNAVAILABLE means its device is gone, and that
# must still page. Without this, the domain rule is a blanket mute.
states "$WORK/s4c.json" button.shelly_restart=unavailable
state "$WORK/st4c.json" button.shelly_restart:432000
run "$WORK/st4c.json" check 1 200 "$WORK/s4c.json"
expect_rc 1 "the SAME button going unavailable still pages"
expect_out "button.shelly_restart" "and names it"
STATELESS=""

printf '\n   ── per-entity grace windows\n'

# ------------------------------------------------------------------
# 4d. One global window cannot serve a door sensor and a lamp that is switched
#     off nightly. Before overrides existed the only escape was the allowlist,
#     which discards the device's real failures too — light.book_floor_lamp was
#     muted exactly that way after paging for 25 h of ordinary use.
#
#     Both halves are asserted, because a long window that never fires is just
#     an allowlist entry with extra steps.
# ------------------------------------------------------------------
states "$WORK/s4d.json" light.lamp=unavailable binary_sensor.front_door=unavailable
OVERRIDES="light.lamp|345600"

# Half one: a night off must stay silent, while the door sensor beside it pages.
state "$WORK/st4d.json" light.lamp:43200 binary_sensor.front_door:43200
run "$WORK/st4d.json" check 1 200 "$WORK/s4d.json"
expect_rc 1 "a 12h switch-off is silent on its long window; the door sensor still pages"
expect_out "binary_sensor.front_door" "the globally-graced entity still pages"
expect_no_out "❌ light.lamp" "the long-window entity does not"

# Half two: gone for a week is NOT ordinary use, and must page.
state "$WORK/st4e.json" light.lamp:604800 binary_sensor.front_door:43200
run "$WORK/st4e.json" check 1 200 "$WORK/s4d.json"
expect_rc 2 "a week of absence pages even on the long window"
expect_out "❌ light.lamp" "the device that never came back is named"

# An override must not leak onto entities it does not match.
OVERRIDES="light.somethingelse|345600"
run "$WORK/st4d.json" check 1 200 "$WORK/s4d.json"
expect_rc 2 "a non-matching override changes nothing"

# A malformed override must be reported, not silently ignored.
OVERRIDES="light.lamp|notanumber"
run "$WORK/st4d.json" check 1 200 "$WORK/s4d.json"
expect_out "ignoring malformed grace override" "a broken override is announced"
OVERRIDES=""

printf '\n   ── device-scoped grace windows (PER-183)\n'

# ------------------------------------------------------------------
# 4f. The Eve doors' battery entities carry older ids than their siblings, so
#     the id pattern `*eve_door_20ebn9901*` missed them and each Thread drop
#     paged on that one entity: 11-11, 11-19, 11-24. Entity ids and device
#     names below are the real ones, from dockassist's registry on 2026-11-25.
# ------------------------------------------------------------------
{
    for e in binary_sensor.entrance_door_battery binary_sensor.eve_door_20ebn9901_door_2 \
             button.eve_door_20ebn9901_identify_2 sensor.eve_door_20ebn9901_battery_2 \
             sensor.eve_door_20ebn9901_battery_voltage_2 update.eve_door_20ebn9901_firmware_2; do
        printf '%s\tEve Door 20EBN9901\tEntrance Door\n' "$e"
    done
    for e in binary_sensor.living_room_balcony_door_battery binary_sensor.eve_door_20ebn9901_door \
             button.eve_door_20ebn9901_identify sensor.eve_door_20ebn9901_battery \
             sensor.eve_door_20ebn9901_battery_voltage update.eve_door_20ebn9901_firmware; do
        printf '%s\tEve Door 20EBN9901\tBalcony Door\n' "$e"
    done
    printf 'light.kitchen\tShelly Duo\t\n'
} > "$WORK/devices.tsv"

states "$WORK/s4f.json" \
    binary_sensor.entrance_door_battery=unavailable \
    sensor.eve_door_20ebn9901_battery_2=unavailable \
    binary_sensor.front_door=unavailable

# The bug, replayed: the old id pattern leaves the battery entity on 15 min.
OVERRIDES="*eve_door_20ebn9901*|86400"
state "$WORK/st4f.json" binary_sensor.entrance_door_battery:3600 \
    sensor.eve_door_20ebn9901_battery_2:3600 binary_sensor.front_door:1200
run "$WORK/st4f.json" check 1 200 "$WORK/s4f.json"
expect_out "❌ binary_sensor.entrance_door_battery" "the old id pattern misses the battery entity (the bug)"

OVERRIDES="device:Eve Door 20EBN9901|86400"
DEVCODE=200
DEVFILE="$WORK/devices.tsv"

# Acceptance 1 and 3: an hour-long drop is silent; an unrelated entity 20 min
# down, past its 15 min window, still pages.
run "$WORK/st4f.json" check 1 200 "$WORK/s4f.json"
expect_rc 1 "a 1 h door drop is silent on the device window; the unrelated entity pages"
expect_no_out "❌ binary_sensor.entrance_door_battery" "the battery entity is covered by its device"
expect_no_out "❌ sensor.eve_door_20ebn9901_battery_2" "and so is its sibling"
expect_out "❌ binary_sensor.front_door" "the entity outside the device is named"
expect_out "device grace 1440 min for 'Eve Door 20EBN9901': 12 entities" \
    "the run states how many entities the device override covers"

# Acceptance 2, forced: past 24 h the same device pages.
state "$WORK/st4g.json" binary_sensor.entrance_door_battery:90000 \
    sensor.eve_door_20ebn9901_battery_2:90000 binary_sensor.front_door:1200
run "$WORK/st4g.json" check 1 200 "$WORK/s4f.json"
expect_rc 3 "a door gone longer than 24 h pages on every entity, battery included"
expect_out "❌ binary_sensor.entrance_door_battery" "the battery entity is named"

# The user-given name matches too, and a device override stays on its device.
states "$WORK/s4h.json" binary_sensor.entrance_door_battery=unavailable \
    binary_sensor.living_room_balcony_door_battery=unavailable
state "$WORK/st4h.json" binary_sensor.entrance_door_battery:3600 \
    binary_sensor.living_room_balcony_door_battery:3600
OVERRIDES="device:Entrance Door|86400"
run "$WORK/st4h.json" check 1 200 "$WORK/s4h.json"
expect_rc 1 "a user-given device name scopes the window to that one door"
expect_out "❌ binary_sensor.living_room_balcony_door_battery" "the other door is not covered by it"

# A failed lookup must be loud and say why, never a quiet fallback.
OVERRIDES="device:Eve Door 20EBN9901|86400"
DEVCODE=500
run "$WORK/st4f.json" check 1 200 "$WORK/s4f.json"
expect_out "❌ device lookup failed (HTTP 500" "a failed device lookup is named"
expect_rc 4 "and pages, with the door entities back on the global window"

DEVCODE=200
: > "$WORK/devices.empty"
DEVFILE="$WORK/devices.empty"
state "$WORK/st4i.json" binary_sensor.front_door:60
run "$WORK/st4i.json" check 1 200 "$WORK/s4f.json"
expect_out "mapped no entity to a device" "an empty device map is a failure, not an empty answer"
expect_rc 1 "and pages even with nothing else past grace"

# Report mode shows the failure but still never pages.
run "$WORK/st4i.json" report 1 200 "$WORK/s4f.json"
expect_rc 0 "report mode stays at exit 0 with a failed lookup"
expect_out "device lookup failed" "but shows it"

# Not asked ("-", which only HA being down produces) and no override: silent.
OVERRIDES=""
DEVCODE="-"
DEVFILE=""
run "$WORK/st4i.json" check 1 200 "$WORK/s4f.json"
expect_no_out "device lookup" "a lookup that was not run, with no override, reports nothing"

printf '\n   ── alert lines name the device (PER-184)\n'

# ------------------------------------------------------------------
# 4j. agent-lxc keys an HA incident by the device the alert line names, so
#     a new device failing under this same check is a new incident. The tail
#     uses the user-given name first, as HA itself does. An entity with no
#     device gets no tail and keys by its id.
# ------------------------------------------------------------------
states "$WORK/s4j.json" binary_sensor.entrance_door_battery=unavailable \
    light.kitchen=unavailable binary_sensor.front_door=unavailable
state "$WORK/st4j.json" binary_sensor.entrance_door_battery:1200 \
    light.kitchen:1200 binary_sensor.front_door:1200
DEVCODE=200
DEVFILE="$WORK/devices.tsv"
run "$WORK/st4j.json" check 1 200 "$WORK/s4j.json"
expect_rc 3 "without an override the lookup still runs, and every past-grace entity pages"
expect_out "❌ binary_sensor.entrance_door_battery = unavailable for 20 min (past its 15 min grace) — device: Entrance Door" \
    "the tail names the user-given device name"
expect_out "❌ light.kitchen = unavailable for 20 min (past its 15 min grace) — device: Shelly Duo" \
    "and HA's own name when there is no user-given one"
expect_out "❌ binary_sensor.front_door = unavailable for 20 min (past its 15 min grace)" \
    "an entity with no device is still named"
expect_no_out "front_door = unavailable for 20 min (past its 15 min grace) —" "with no tail"

# Without an override a failed lookup only costs the tail: it warns, and must
# not page, nor print a ❌ line that agent-lxc would key as a fault.
DEVCODE=500
run "$WORK/st4j.json" check 1 200 "$WORK/s4j.json"
expect_rc 3 "a failed lookup with no override does not add to the exit code"
expect_out "⚠️  device lookup failed (HTTP 500" "it is reported as a warning"
expect_no_out "❌ device lookup" "not as a fault"
expect_no_out "— device:" "and the alert lines carry no tail"
DEVCODE="-"
DEVFILE=""

printf '\n   ── recovery\n'

# ------------------------------------------------------------------
# 5. A recovered entity clears and is reported.
# ------------------------------------------------------------------
states "$WORK/s5.json" binary_sensor.front_door=off binary_sensor.back_door=on
state "$WORK/st5.json" binary_sensor.front_door:432000 binary_sensor.back_door:432000
run "$WORK/st5.json" check 1 200 "$WORK/s5.json"
expect_rc 0 "recovered entities clear the fault"
expect_out "recovered: binary_sensor.front_door" "the recovery is reported"

if python3 -c "
import json,sys
d=json.load(open('$WORK/st5.json'))
sys.exit(0 if d['entities']=={} else 1)"; then
    pass "recovered entities are dropped from the state file"
else
    fail "state file still holds recovered entities — ages would never reset"
fi

printf '\n   ── a check that cannot see is not a check that is happy\n'

# ------------------------------------------------------------------
# 6. Every way the API can fail to answer must be a failure, never a green.
#    This is the exact class of bug item 15 was: silence read as health.
# ------------------------------------------------------------------
printf 'not json at all' > "$WORK/s6.json"
rm -f "$WORK/st6.json"
run "$WORK/st6.json" check 1 200 "$WORK/s6.json"
expect_rc 1 "unparseable JSON is a failure, not an absence of faults"

# Zero entities is what HA's API answers for a few seconds after every start,
# before its integrations load (PER-247: the 2026-12-18 update paged on it).
# It waits out the grace window like an unreachable API, holding the clocks.
printf '[]' > "$WORK/s7.json"
state "$WORK/st7.json" binary_sensor.keeper:7200
run "$WORK/st7.json" check 1 200 "$WORK/s7.json"
expect_rc 0 "zero entities just after an HA restart waits out the grace window"
expect_out "⚠️  HA /api/states returned zero entities" "and warns rather than claiming health"
expect_out "inside the 15 min grace window" "and says it is inside grace"
expect_no_out "❌" "with no ❌ line for the wrapper to page on"

if python3 -c "
import json,sys,time
d=json.load(open('$WORK/st7.json'))
age=time.time()-d['entities']['binary_sensor.keeper']
sys.exit(0 if age > 7000 and isinstance(d['api_down_since'], int) else 1)"; then
    pass "an empty list holds the entity clocks and starts the grace clock"
else
    fail "an empty list reset the entity clocks or did not start the grace clock"
fi

# ...but an HA that is still empty an hour later is broken, and must page.
api_down_state "$WORK/st7b.json" 3600
run "$WORK/st7b.json" check 1 200 "$WORK/s7.json"
expect_rc 1 "zero entities past the grace window pages — HA always has entities"
expect_out "❌ HA /api/states returned zero entities" "and says the list was empty"

if python3 -c "
import json,sys,time
d=json.load(open('$WORK/st7b.json'))
age=time.time()-d['entities']['binary_sensor.keeper']
sys.exit(0 if age > 7000 else 1)"; then
    pass "entity ages survive a sustained empty list"
else
    fail "entity ages were reset by the empty list"
fi

printf '{"message":"Invalid access token"}' > "$WORK/s8.json"
rm -f "$WORK/st8.json"
run "$WORK/st8.json" check 1 200 "$WORK/s8.json"
expect_rc 1 "an auth error object is a failure"
expect_out "Invalid access token" "and the reason HA gave is surfaced"

# ------------------------------------------------------------------
# 7. API unreachable: quiet briefly (restart), loud when sustained.
# ------------------------------------------------------------------
rm -f "$WORK/st9.json"
run "$WORK/st9.json" check 0 000 "$WORK/missing.json"
expect_rc 0 "a momentarily unreachable API waits out the grace window"

api_down_state "$WORK/st10.json" 3600
run "$WORK/st10.json" check 0 000 "$WORK/missing.json"
expect_rc 1 "an API unreachable for an hour pages"
expect_out "UNKNOWN, not healthy" "and refuses to call unknown health"

# An outage must not hand every broken entity a fresh grace window on recovery.
if python3 -c "
import json,sys,time
d=json.load(open('$WORK/st10.json'))
age=time.time()-d['entities']['binary_sensor.keeper']
sys.exit(0 if age > 7000 else 1)"; then
    pass "entity ages survive an API outage — no free grace window on recovery"
else
    fail "entity ages were reset by the API outage"
fi

# ------------------------------------------------------------------
# 8. A corrupt state file loses ages, so it must say so rather than restart
#    every clock in silence.
# ------------------------------------------------------------------
printf 'this is not json' > "$WORK/st11.json"
run "$WORK/st11.json" check 1 200 "$WORK/s1.json"
expect_rc 1 "a corrupt state file is reported"
expect_out "was unreadable and has been rebuilt" "and explains what was lost"

printf '\n   ── report mode\n'

# ------------------------------------------------------------------
# 9. Report mode is for tuning the allowlist, so it must never page.
# ------------------------------------------------------------------
state "$WORK/st12.json" binary_sensor.front_door:432000 binary_sensor.back_door:432000
run "$WORK/st12.json" report 1 200 "$WORK/s1.json"
expect_rc 0 "report mode never exits non-zero, even with live faults"
expect_out "ALERTING" "but it does show what would have paged"

printf '\n   ── cron reality\n'

# ------------------------------------------------------------------
# 10. cron runs with no LANG. The ❌ markers must survive that.
#
#     Scope, measured rather than assumed (dockassist, Python 3.11.2,
#     2026-08-23): PEP 540 already forces UTF-8 mode under an empty environment
#     and under LC_ALL=C, so the template's PYTHONIOENCODING is defence rather
#     than a rescue — no reachable locale on that host produced ASCII stdout.
#     Both are asserted: that the pin is present, and that the check genuinely
#     runs in a stripped environment WITHOUT relying on the pin.
# ------------------------------------------------------------------
if grep -q 'PYTHONIOENCODING=utf-8' "$TEMPLATE"; then
    pass "template pins PYTHONIOENCODING"
else
    fail "template no longer pins PYTHONIOENCODING"
fi

state "$WORK/st13.json" binary_sensor.front_door:432000 binary_sensor.back_door:432000
OUT=$(env -i HA_ALLOWLIST="" LC_ALL=C \
      "$(command -v python3)" "$WORK/check.py" "$WORK/st13.json" "$GRACE" check 1 200 "$WORK/s1.json" 2>&1)
RC=$?
expect_rc 2 "the check runs in a stripped, cron-like environment"
expect_out "binary_sensor.front_door" "and still names the failing entity"
expect_out "❌" "and the ❌ marker survives an ASCII locale"

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf 'PASS\n'
    exit 0
fi
printf 'FAIL (%s)\n' "$failures"
exit 1
