#!/bin/sh
# Runs the plex role's preferences tasks on localhost against a fake Plex API.
#
#   tests/unit/plex_preferences_test.sh
#
# The fake answers GET /:/prefs like Plex (MediaContainer.Setting, typed values,
# 401 without the token) and applies PUT /:/prefs?id=value, logging each PUT.
# Cases: --check sends nothing; a real run sets only what differs, booleans as
# 1/0; a second run changes nothing; an unknown id fails before any PUT; a
# server that answers 200 but keeps the old value fails the read-back; a wrong
# token fails. Needs python3 and ansible-playbook; no host, no vault.
set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
WORK=$(mktemp -d)
trap 'kill "$SERVER" 2>/dev/null; wait "$SERVER" 2>/dev/null; rm -rf "$WORK"' EXIT

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

printf '\n── plex role: preferences over the local API\n'

command -v ansible-playbook > /dev/null 2>&1 || { fail "ansible-playbook not on PATH"; exit 1; }

cat > "$WORK/fake_plex.py" <<'EOF'
import json, os, sys, urllib.parse
from http.server import BaseHTTPRequestHandler, HTTPServer

WORK = sys.argv[1]
STATE = os.path.join(WORK, "state.json")
TOKEN = "fake-token-123"

def load():
    with open(STATE) as f:
        return json.load(f)

class Plex(BaseHTTPRequestHandler):
    def _auth(self):
        if self.headers.get("X-Plex-Token") != TOKEN:
            self.send_response(401); self.end_headers(); return False
        return True

    def do_GET(self):
        if not self._auth():
            return
        st = load()
        body = json.dumps({"MediaContainer": {"size": len(st["settings"]), "Setting": [
            {"id": k, "type": v["type"], "value": v["value"]} for k, v in st["settings"].items()]}}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_PUT(self):
        if not self._auth():
            return
        st = load()
        query = urllib.parse.urlparse(self.path).query
        with open(os.path.join(WORK, "puts.log"), "a") as f:
            f.write(query + "\n")
        if not st.get("ignore_put"):
            for k, v in urllib.parse.parse_qsl(query):
                s = st["settings"][k]
                s["value"] = (v in ("1", "true")) if s["type"] == "bool" else (int(v) if s["type"] == "int" else v)
            with open(STATE, "w") as f:
                json.dump(st, f)
        self.send_response(200); self.end_headers()

    def log_message(self, *a):
        pass

srv = HTTPServer(("127.0.0.1", 0), Plex)
with open(os.path.join(WORK, "port"), "w") as f:
    f.write(str(srv.server_port))
srv.serve_forever()
EOF

# Plex's defaults for the settings cobra manages, plus one it does not.
reset_state() { # [ignore_put]
    cat > "$WORK/state.json" <<EOF
{"ignore_put": ${1:-false}, "settings": {
 "LanNetworksBandwidth": {"type": "text", "value": ""},
 "ScheduledLibraryUpdateInterval": {"type": "int", "value": 900},
 "ScannerLowPriority": {"type": "bool", "value": false},
 "DlnaEnabled": {"type": "bool", "value": true},
 "ButlerStartHour": {"type": "int", "value": 2},
 "ButlerEndHour": {"type": "int", "value": 5},
 "GenerateIntroMarkerBehavior": {"type": "text", "value": "asap"},
 "GenerateCreditsMarkerBehavior": {"type": "text", "value": "asap"},
 "GdmEnabled": {"type": "bool", "value": true}}}
EOF
    : > "$WORK/puts.log"
}
reset_state

python3 -I "$WORK/fake_plex.py" "$WORK" &
SERVER=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$WORK/port" ] && break; sleep 0.3; done
PORT=$(cat "$WORK/port" 2>/dev/null) || { fail "fake Plex did not start"; exit 1; }

printf '<?xml version="1.0" encoding="utf-8"?>\n<Preferences FriendlyName="cobra" PlexOnlineToken="fake-token-123" DlnaEnabled="1"/>\n' > "$WORK/Preferences.xml"

cat > "$WORK/play.yml" <<'EOF'
- name: Plex preferences
  hosts: localhost
  gather_facts: false
  tasks:
    - name: Run the role's preferences tasks
      ansible.builtin.import_role:
        name: services/plex
        tasks_from: preferences
EOF
: > "$WORK/ansible.cfg"

# The values group_vars/media.yml sets, read from the file itself.
sed -n '/^plex_preferences:/,/^$/p' "$REPO_ROOT/ansible/inventory/group_vars/media.yml" > "$WORK/prefs.yml"
grep -q 'DlnaEnabled: false' "$WORK/prefs.yml" || fail "could not read plex_preferences from group_vars/media.yml"

play() { # <extra ansible-playbook args...> → exit status; output in $WORK/out
    (cd "$WORK" && ANSIBLE_CONFIG="$WORK/ansible.cfg" ANSIBLE_ROLES_PATH="$REPO_ROOT/ansible/roles" \
        ANSIBLE_LOCALHOST_WARNING=false ANSIBLE_INVENTORY_UNPARSED_WARNING=false \
        ansible-playbook -i localhost, -c local play.yml -e @prefs.yml -e ansible_become=false \
        -e plex_api_url="http://127.0.0.1:$PORT" -e plex_preferences_file="$WORK/Preferences.xml" "$@" \
        > "$WORK/out" 2>&1)
}
changed() { sed -n 's/.*changed=\([0-9]*\).*/\1/p' "$WORK/out" | tail -1; }
puts() { grep -c . "$WORK/puts.log"; }
value() { python3 -c "import json,sys; print(json.load(open('$WORK/state.json'))['settings'][sys.argv[1]]['value'])" "$1"; }
show() { sed 's/^/        /' "$WORK/out" | tail -12; }

# 1 ── --check: reports the differences, sends nothing.
if play --check && [ "$(puts)" -eq 0 ] && [ "$(changed)" -ge 1 ]; then
    pass "--check reports changes (changed=$(changed)) and sends no PUT"
else
    fail "--check: expected changed>=1 and 0 PUTs, got changed=$(changed), $(puts) PUTs"; show
fi

# 2 ── real run: one PUT per differing setting, booleans as 1/0, values hold.
WANT=$(grep -c '^  [A-Za-z]*:' "$WORK/prefs.yml")
if play && [ "$(puts)" -eq "$WANT" ]; then
    pass "a real run sends one PUT for each of the $WANT differing settings"
else
    fail "real run: expected success and $WANT PUTs, got $(puts)"; show
fi
if grep -qx 'DlnaEnabled=0' "$WORK/puts.log" && grep -qx 'ScannerLowPriority=1' "$WORK/puts.log"; then
    pass "booleans go over the API as 1/0"
else
    fail "booleans were not sent as 1/0: $(tr '\n' ' ' < "$WORK/puts.log")"
fi
if grep -qx 'LanNetworksBandwidth=10.30.20.0%2F24%2C10.30.40.0%2F24%2C10.30.41.0%2F24%2C10.30.80.0%2F24%2C10.30.100.0%2F24' "$WORK/puts.log"; then
    pass "the LAN list is URL-encoded"
else
    fail "the LAN list was not sent URL-encoded: $(grep Lan "$WORK/puts.log")"
fi
if [ "$(value DlnaEnabled)" = False ] && [ "$(value ButlerEndHour)" = 4 ] \
    && [ "$(value GenerateIntroMarkerBehavior)" = scheduled ] && [ "$(value GdmEnabled)" = True ]; then
    pass "the server holds the new values; an unmanaged setting is untouched"
else
    fail "server state: DlnaEnabled=$(value DlnaEnabled) ButlerEndHour=$(value ButlerEndHour) Intro=$(value GenerateIntroMarkerBehavior) GdmEnabled=$(value GdmEnabled)"
fi

# 3 ── second run: nothing differs, nothing sent.
: > "$WORK/puts.log"
if play && [ "$(changed)" = 0 ] && [ "$(puts)" -eq 0 ]; then
    pass "a second run is changed=0 with no PUT"
else
    fail "second run: changed=$(changed), $(puts) PUTs"; show
fi

# 4 ── one setting drifts (set by hand in Plex Web): only it is set back.
python3 -c "import json; p='$WORK/state.json'; s=json.load(open(p)); s['settings']['DlnaEnabled']['value']=True; json.dump(s,open(p,'w'))"
if play && [ "$(puts)" -eq 1 ] && grep -qx 'DlnaEnabled=0' "$WORK/puts.log"; then
    pass "a drifted setting is the only one set back"
else
    fail "drift: expected 1 PUT DlnaEnabled=0, got $(tr '\n' ' ' < "$WORK/puts.log")"; show
fi

# 5 ── an id Plex does not have fails before any PUT.
reset_state
if play -e '{"plex_preferences": {"DlnaEnabled": false, "NoSuchSetting": 1}}'; then
    fail "an unknown setting id passed"
elif grep -q 'Plex has no setting named NoSuchSetting' "$WORK/out" && [ "$(puts)" -eq 0 ]; then
    pass "an unknown setting id fails, with no PUT"
else
    fail "unknown id: wrong failure or PUTs sent ($(puts))"; show
fi

# 6 ── a server that answers 200 but keeps the old value fails the read-back.
reset_state true
if play; then
    fail "a PUT the server ignored passed"
elif grep -q 'after the change, not' "$WORK/out"; then
    pass "a setting that did not take fails the read-back"
else
    fail "ignored PUT: failed for another reason"; show
fi

# 7 ── a wrong token: the first API call fails, nothing sent.
reset_state
sed 's/fake-token-123/wrong-token/' "$WORK/Preferences.xml" > "$WORK/p2" && mv "$WORK/p2" "$WORK/Preferences.xml"
if play; then
    fail "a wrong token passed"
elif grep -B3 '^fatal: \[localhost\]' "$WORK/out" | grep -q "Read the server's current preferences" && [ "$(puts)" -eq 0 ]; then
    pass "a wrong token fails at the first API read, with no PUT"
else
    fail "wrong token: wrong failure or PUTs sent"; show
fi
if grep -q 'fake-token-123\|wrong-token' "$WORK/out"; then
    fail "the token appears in Ansible's output"
else
    pass "the token never appears in Ansible's output"
fi

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '   ALL PASS\n\n'
    exit 0
fi
printf '   %d FAILED\n\n' "$failures"
exit 1
