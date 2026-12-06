#!/bin/sh
#
# DNS failover safety net for Unbound on OPNsense (PER-217).
#
# Unbound forwards "." to the four in-tunnel Mullvad resolvers. If all four stop
# answering, the house has no DNS, and OPNsense cannot fall back by itself. This
# script is that fallback: after FAILURE_THRESHOLD consecutive minutes with no
# Mullvad resolver answering, it ENABLES one extra forwarder, 1.1.1.1, that it
# owns. After RECOVERY_THRESHOLD healthy minutes it DISABLES it again. Failing
# open to Cloudflare is deliberate (Ignacio, 2026-12-06): privacy degrades, DNS
# keeps working.
#
# How it switches: through the OPNsense API, never by editing /conf/config.xml.
#   POST api/unbound/settings/toggle_forward/<uuid>/<0|1>
#   POST api/unbound/service/reconfigure
# The account holds only "Services: Unbound" (page-services-unbound) and no SSH
# key. Setup and the reasoning are in docs/DNS_FAILOVER.md.
#
# Why it only ever touches its own forwarder: switching back must not undo GUI
# changes made during an outage. The 2025 version restored a copy of
# config.xml, which would have lost them, and as `choco` it could never write
# config.xml at all (0640 wwwonly:wheel), so it died at its first `cp`,
# silently, every minute.
#
# How a failure reaches a person: Slack, from this script. Cron output on the
# firewall reaches nobody (there is no sendmail), so every failure path pages.
# An unexpected exit pages via the EXIT trap. Repeats are throttled to one per
# ALERT_REPEAT_SECONDS per topic, never silenced. Each topic sends a "resolved"
# message when it clears.
#
# The firewall resolves its own names through 1.1.1.1 (/etc/resolv.conf), not
# Unbound, so Slack stays reachable while the tunnels are down.
#
# Usage:
#   monitor_dns_failover.sh <alert_webhook_id> <log_webhook_id>   # cron, every minute
#   monitor_dns_failover.sh --status      # read-only: is the net armed?
#   monitor_dns_failover.sh --provision   # create the disabled forwarder, once
#   monitor_dns_failover.sh --switch-back # disable the forwarder now (abort)
#
# Supervised test: while $SIMULATE_FLAG exists and is under an hour old, the
# Mullvad probe reports "down" and every message says SIMULATED. Runbook:
# docs/DNS_FAILOVER.md.

set -eu

# FreeBSD cron's PATH stops at /usr/bin:/bin; curl and python3 live under
# /usr/local. Appended, not prepended, so the unit tests' stubs still win.
PATH="$PATH:/usr/local/bin:/usr/local/sbin"
export PATH

VPN_RESOLVERS="10.64.0.1 10.64.0.3 10.64.0.7 10.64.0.11"
FALLBACK_DNS="1.1.1.1"
# The forwarder this script owns is the one with this server AND this
# description. A 1.1.1.1 forwarder added by hand is never touched.
FALLBACK_DESCRIPTION="DNS failover - managed by monitor_dns_failover.sh, keep disabled"
FAILURE_THRESHOLD=3        # minutes with no Mullvad resolver answering
RECOVERY_THRESHOLD=3       # minutes with one answering again
SELFTEST_INTERVAL=3600     # how often a healthy run proves the switch is armed
ALERT_REPEAT_SECONDS=1800  # repeat interval for an unresolved page

# Overridable only so tests/unit/monitor_dns_failover_test.sh can run it on a laptop.
STATE_FILE="${DNS_FAILOVER_STATE:-/tmp/dns_failover_state}"
LOG_FILE="${DNS_FAILOVER_LOG:-$HOME/.logs/dns_failover.log}"
CREDS_FILE="${DNS_FAILOVER_CREDS:-$HOME/.config/opnsense_failover_api.creds}"
API_BASE="${DNS_FAILOVER_API:-https://127.0.0.1}"
# In choco's 0700 ~/.config, not /tmp: in /tmp any local account could force
# the house onto Cloudflare.
SIMULATE_FLAG="${DNS_FAILOVER_SIMULATE:-$HOME/.config/dns_failover_simulate_outage}"

MODE=run
case "${1:-}" in
  --status|--provision|--switch-back) MODE="${1#--}" ;;
  *)
    if [ $# -lt 2 ]; then
      echo "Usage: $0 <alert_webhook_id> <log_webhook_id> | --status | --provision" >&2
      exit 2
    fi
    ALERT_WEBHOOK="https://hooks.slack.com/services/$1"
    LOG_WEBHOOK="https://hooks.slack.com/services/$2"
    ;;
esac

WORK=$(mktemp -d "${TMPDIR:-/tmp}/dns_failover.XXXXXX")
PAGED=0

log() {
  printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE" 2>/dev/null || true
}

# ── Slack ────────────────────────────────────────────────────────────────────

# slack <webhook> <text>: returns non-zero unless Slack answered 200.
slack() {
  _code=$(printf '%s' "$2" |
    python3 -c 'import json, sys; print(json.dumps({"text": sys.stdin.read()}))' |
    curl -s --max-time 10 -o /dev/null -w '%{http_code}' -X POST \
      -H 'Content-Type: application/json' --data-binary @- "$1" 2>/dev/null) || _code=000
  if [ "$_code" = 200 ]; then
    log "slack: sent: $(printf '%s' "$2" | head -n 1)"
    return 0
  fi
  log "slack: FAILED (HTTP $_code): $(printf '%s' "$2" | head -n 1)"
  return 1
}

# page <topic> <text>: alert channel, at most once per ALERT_REPEAT_SECONDS per
# topic. The topic stays open until resolve <topic> is called.
page() {
  PAGED=1
  _flag="$STATE_FILE.alert-$1"
  _now=$(date +%s)
  _last=$(cat "$_flag" 2>/dev/null || echo 0)
  case "$_last" in ''|*[!0-9]*) _last=0 ;; esac
  if [ $((_now - _last)) -lt "$ALERT_REPEAT_SECONDS" ]; then
    log "page [$1] suppressed, repeats in $((ALERT_REPEAT_SECONDS - _now + _last))s: $(printf '%s' "$2" | head -n 1)"
    return 0
  fi
  # Only a delivered page starts the repeat clock: an undelivered one retries
  # next minute.
  if slack "$ALERT_WEBHOOK" "$2"; then
    echo "$_now" > "$_flag"
  fi
}

# resolve <topic> <text>: if a page on <topic> is open, say it cleared.
resolve() {
  _flag="$STATE_FILE.alert-$1"
  [ -e "$_flag" ] || return 0
  if slack "$ALERT_WEBHOOK" "$2"; then
    rm -f "$_flag"
  fi
}

# ── OPNsense API ─────────────────────────────────────────────────────────────

# api <GET|POST> <path> [json]: the reply lands in $WORK/body. Returns 0 only for
# HTTP 200 with a JSON body. Otherwise API_ERR says why. The sweep_api lessons
# hold here too (docs/OPNSENSE_API.md): no --location, because a 302 is how
# OPNsense answers a missing credential, and the body must be JSON, because a
# 401 is JSON too, so "is JSON" alone does not prove success.
api() {
  API_ERR=""
  if [ ! -r "$CREDS_FILE" ]; then
    API_ERR="credential file $CREDS_FILE is missing or unreadable"
    return 1
  fi
  _key=$(sed -n 's/^key=//p' "$CREDS_FILE")
  _secret=$(sed -n 's/^secret=//p' "$CREDS_FILE")
  if [ -z "$_key" ] || [ -z "$_secret" ]; then
    API_ERR="credential file $CREDS_FILE has no key= or secret= line"
    return 1
  fi
  _rc=0
  # -k: loopback. Nothing without root on the firewall can sit between this
  # script and the web GUI on 127.0.0.1, and with root the API key is moot.
  # Pinning (as the sweep does from the LAN) would add a re-pin chore and buy
  # nothing.
  # The secret reaches curl as a config file on stdin, never argv.
  if [ "$1" = POST ]; then
    _data='{}'
    if [ $# -ge 3 ]; then _data=$3; fi
    _code=$(printf 'user = "%s:%s"\n' "$_key" "$_secret" |
      curl -K - -s -k --max-time 30 -o "$WORK/body" -w '%{http_code}' -X POST \
        -H 'Content-Type: application/json' -d "$_data" \
        "$API_BASE/$2" 2>/dev/null) || _rc=$?
  else
    _code=$(printf 'user = "%s:%s"\n' "$_key" "$_secret" |
      curl -K - -s -k --max-time 30 -o "$WORK/body" -w '%{http_code}' \
        "$API_BASE/$2" 2>/dev/null) || _rc=$?
  fi
  if [ "$_rc" -ne 0 ]; then
    API_ERR="curl exit $_rc calling $2 (6/7/28: the web GUI on $API_BASE did not answer)"
    return 1
  fi
  case "$_code" in
    200) ;;
    302) API_ERR="HTTP 302 on $2: no usable credential reached the API"; return 1 ;;
    401) API_ERR="HTTP 401 on $2: key/secret rejected (revoked, regenerated or account disabled)"; return 1 ;;
    403) API_ERR="HTTP 403 on $2: the API user lacks the Services: Unbound privilege"; return 1 ;;
    *) API_ERR="HTTP $_code on $2"; return 1 ;;
  esac
  if ! python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "$WORK/body" 2>/dev/null; then
    API_ERR="HTTP 200 on $2 but the body is not JSON"
    return 1
  fi
}

# json <key>: one top-level string field of the last API reply.
json() {
  python3 -c 'import json, sys; v = json.load(open(sys.argv[1])).get(sys.argv[2], ""); print(v if isinstance(v, str) else json.dumps(v))' \
    "$WORK/body" "$1"
}

# find_entry: sets ENTRY_COUNT, plus ENTRY_UUID and ENTRY_ENABLED when there is
# exactly one owned forwarder.
find_entry() {
  ENTRY_COUNT=0 ENTRY_UUID="" ENTRY_ENABLED=""
  api GET api/unbound/settings/search_forward || return 1
  python3 - "$WORK/body" "$FALLBACK_DNS" "$FALLBACK_DESCRIPTION" > "$WORK/entry" <<'PY' || { API_ERR="search_forward reply has no rows list"; return 1; }
import json, sys
body, server, description = sys.argv[1:4]
rows = json.load(open(body))["rows"]
mine = [r for r in rows if r.get("server") == server and r.get("description") == description]
print(len(mine))
for r in mine:
    print(r.get("uuid", ""), r.get("enabled", ""))
PY
  ENTRY_COUNT=$(sed -n 1p "$WORK/entry")
  if [ "$ENTRY_COUNT" = 1 ]; then
    read -r ENTRY_UUID ENTRY_ENABLED <<EOF
$(sed -n 2p "$WORK/entry")
EOF
  fi
}

# require_one_entry: find_entry, and FAIL says why unless exactly one exists.
require_one_entry() {
  FAIL=""
  if ! find_entry; then FAIL="$API_ERR"; return 1; fi
  case "$ENTRY_COUNT" in
    1) ;;
    0) FAIL="no forwarder for $FALLBACK_DNS described '$FALLBACK_DESCRIPTION' exists. Run: monitor_dns_failover.sh --provision"; return 1 ;;
    *) FAIL="$ENTRY_COUNT forwarders match '$FALLBACK_DESCRIPTION'; expected exactly one. Delete the extras in the GUI"; return 1 ;;
  esac
  case "$ENTRY_ENABLED" in
    0|1) ;;
    *) FAIL="the failover forwarder reports enabled='$ENTRY_ENABLED', expected 0 or 1"; return 1 ;;
  esac
}

# switch_to <1|0>: enable (fallback) or disable (back to Mullvad only) the owned
# forwarder, apply it, then read it back. FAIL says why on failure.
switch_to() {
  require_one_entry || return 1
  if [ "$ENTRY_ENABLED" != "$1" ]; then
    if ! api POST "api/unbound/settings/toggle_forward/$ENTRY_UUID/$1"; then
      FAIL="toggle: $API_ERR"; return 1
    fi
    _result=$(json result)
    case "$1:$_result" in
      1:Enabled|0:Disabled) ;;
      *) FAIL="toggle_forward answered result='$_result'"; return 1 ;;
    esac
  fi
  if ! api POST api/unbound/service/reconfigure; then
    FAIL="reconfigure: $API_ERR"; return 1
  fi
  _status=$(json status | tr '[:upper:]' '[:lower:]')
  if [ "$_status" != ok ]; then
    FAIL="reconfigure answered status='$_status' (Unbound may not have picked up the change)"; return 1
  fi
  require_one_entry || { FAIL="read-back: $FAIL"; return 1; }
  if [ "$ENTRY_ENABLED" != "$1" ]; then
    FAIL="toggle reported success but the forwarder still reads enabled=$ENTRY_ENABLED"; return 1
  fi
}

# ── Probes ───────────────────────────────────────────────────────────────────

# simulating: the supervised-test flag exists and is under 60 minutes old. An
# older one is ignored, so a forgotten flag cannot keep the house on Cloudflare.
simulating() {
  [ -e "$SIMULATE_FLAG" ] && [ -n "$(find "$SIMULATE_FLAG" -mmin -60 2>/dev/null)" ]
}

# Any answer from a Mullvad resolver proves its tunnel carries DNS.
vpn_healthy() {
  if simulating; then
    return 1
  fi
  for _r in $VPN_RESOLVERS; do
    if drill @"$_r" mullvad.net A > /dev/null 2>&1; then
      return 0
    fi
  done
  return 1
}

fallback_reachable() {
  drill @"$FALLBACK_DNS" cloudflare.com A > /dev/null 2>&1
}

# After a switch: does Unbound itself now resolve? Reported, not enforced.
# Unbound has just restarted and may need a few seconds.
unbound_answers() {
  drill @127.0.0.1 cloudflare.com A 2>/dev/null | grep -q 'rcode: NOERROR'
}

# ── State ────────────────────────────────────────────────────────────────────
# state|failures|recoveries|last_selftest_epoch. The pre-PER-217 file carried
# the mode in the 4th field ("vpn"). Read as 0, it runs a self-test at once.

read_state() {
  STATE=healthy FAIL_N=0 OK_N=0 SELFTEST_AT=0
  if [ -f "$STATE_FILE" ]; then
    IFS='|' read -r STATE FAIL_N OK_N SELFTEST_AT < "$STATE_FILE" || true
  fi
  case "$STATE" in healthy|failed) ;; *) STATE=healthy ;; esac
  case "$FAIL_N" in ''|*[!0-9]*) FAIL_N=0 ;; esac
  case "$OK_N" in ''|*[!0-9]*) OK_N=0 ;; esac
  case "$SELFTEST_AT" in ''|*[!0-9]*) SELFTEST_AT=0 ;; esac
}

write_state() {
  echo "${STATE}|${FAIL_N}|${OK_N}|${SELFTEST_AT}" > "$STATE_FILE"
}

# ── Exit handling ────────────────────────────────────────────────────────────

on_exit() {
  _rc=$?
  set +e
  if [ "$MODE" = run ] && [ "$_rc" -ne 0 ] && [ "$PAGED" -eq 0 ]; then
    page crash "🚨 *DNS failover monitor crashed* (exit $_rc) on opnsense. Until it runs cleanly, the switch to Cloudflare cannot fire.
Last log line: $(tail -n 1 "$LOG_FILE" 2>/dev/null)"
  fi
  rm -rf "$WORK"
  exit "$_rc"
}
trap on_exit EXIT

# Unexpected errors (set -e deaths) land in the log, so the crash page can quote them.
if [ "$MODE" = run ] && { : >> "$LOG_FILE"; } 2>/dev/null; then
  exec 2>> "$LOG_FILE"
fi

# ── One-shot commands ────────────────────────────────────────────────────────

if [ "$MODE" = status ]; then
  printf 'state file %s: %s\n' "$STATE_FILE" "$(cat "$STATE_FILE" 2>/dev/null || echo absent)"
  if require_one_entry; then
    case "$ENTRY_ENABLED" in
      0) echo "ARMED: failover forwarder $ENTRY_UUID exists and is disabled (Unbound forwards to Mullvad only)" ;;
      1) echo "ACTIVE: failover forwarder $ENTRY_UUID is ENABLED (Unbound also forwards to $FALLBACK_DNS)" ;;
    esac
    exit 0
  fi
  echo "NOT ARMED: $FAIL" >&2
  exit 1
fi

if [ "$MODE" = switch-back ]; then
  if switch_to 0; then
    echo "done: failover forwarder $ENTRY_UUID disabled, Unbound reconfigured"
    exit 0
  fi
  echo "FAILED: $FAIL" >&2
  exit 1
fi

if [ "$MODE" = provision ]; then
  if ! find_entry; then echo "FAILED: $API_ERR" >&2; exit 1; fi
  if [ "$ENTRY_COUNT" != 0 ]; then
    if require_one_entry; then
      echo "exists: $ENTRY_UUID (enabled=$ENTRY_ENABLED); nothing to do"; exit 0
    fi
    echo "FAILED: $FAIL" >&2; exit 1
  fi
  # Disabled, so it changes nothing Unbound renders: no reconfigure needed.
  _payload=$(python3 -c 'import json, sys; print(json.dumps({"dot": {"enabled": "0", "type": "forward", "domain": "", "server": sys.argv[1], "port": "53", "description": sys.argv[2]}}))' \
    "$FALLBACK_DNS" "$FALLBACK_DESCRIPTION")
  if ! api POST api/unbound/settings/add_forward "$_payload"; then
    echo "FAILED: $API_ERR" >&2; exit 1
  fi
  if [ "$(json result)" != saved ]; then
    echo "FAILED: add_forward answered: $(cat "$WORK/body")" >&2; exit 1
  fi
  echo "created: $(json uuid) (disabled)"
  exit 0
fi

# ── The state machine (cron, every minute) ───────────────────────────────────

self_test() {
  if ! require_one_entry; then
    page selftest "🚨 *DNS failover NOT ARMED* on opnsense: $FAIL
If all four Mullvad resolvers fail now, Unbound will NOT be switched to $FALLBACK_DNS."
    return 1
  fi
  if [ "$ENTRY_ENABLED" = 1 ]; then
    # Mullvad is healthy, so an enabled fallback only leaks queries to Cloudflare.
    if ! switch_to 0; then
      page selftest "🚨 *DNS failover*: the $FALLBACK_DNS forwarder is enabled while Mullvad is healthy, and disabling it failed: $FAIL
Some DNS queries are going to Cloudflare outside the tunnels."
      return 1
    fi
    slack "$LOG_WEBHOOK" "DNS failover self-test: the $FALLBACK_DNS forwarder was enabled while Mullvad was healthy; disabled it." || true
  fi
  resolve selftest "✅ *DNS failover armed again* on opnsense: the switch to $FALLBACK_DNS can fire."
  SELFTEST_AT=$NOW
}

main() {
  read_state
  NOW=$(date +%s)
  _rc=0
  SIM=""
  if simulating; then
    SIM="🧪 SIMULATED (supervised test; remove $SIMULATE_FLAG to end) "
  elif [ -e "$SIMULATE_FLAG" ]; then
    log "ignoring $SIMULATE_FLAG: older than 60 minutes"
  fi

  if vpn_healthy; then
    FAIL_N=0
    if [ "$STATE" = failed ]; then
      OK_N=$((OK_N + 1))
      if [ "$OK_N" -ge "$RECOVERY_THRESHOLD" ]; then
        if switch_to 0; then
          STATE=healthy OK_N=0 SELFTEST_AT=$NOW
          rm -f "$STATE_FILE.alert-switch"
          log "RECOVERED: Mullvad answering, $FALLBACK_DNS forwarder disabled"
          slack "$ALERT_WEBHOOK" "${SIM}✅ *DNS RECOVERED*
A Mullvad resolver answers again. The $FALLBACK_DNS forwarder is disabled; Unbound forwards through the tunnels only.
Other Unbound settings were not touched, including any changed during the outage." || true
          slack "$LOG_WEBHOOK" "${SIM}DNS failover: recovered, back to Mullvad only" || true
        else
          log "switch back FAILED: $FAIL"
          page switch "${SIM}🚨 *DNS failover could not switch back* on opnsense: $FAIL
Mullvad answers again, but Unbound still also forwards to $FALLBACK_DNS (privacy degraded). Retrying every minute."
          _rc=1
        fi
      fi
    else
      OK_N=0
      resolve switch "✅ *DNS*: a Mullvad resolver answers again; the earlier failover alert is resolved."
      if [ $((NOW - SELFTEST_AT)) -ge "$SELFTEST_INTERVAL" ]; then
        self_test || _rc=1
      fi
    fi
  else
    OK_N=0
    if [ "$STATE" = healthy ]; then
      FAIL_N=$((FAIL_N + 1))
      if [ "$FAIL_N" -ge "$FAILURE_THRESHOLD" ]; then
        # FAIL_N stays at or above the threshold until a switch succeeds, so
        # every minute retries. Pages repeat at most every ALERT_REPEAT_SECONDS.
        if ! fallback_reachable; then
          log "CRITICAL: Mullvad and $FALLBACK_DNS both unreachable"
          page switch "🚨 *DNS CRITICAL* on opnsense: all four Mullvad resolvers AND $FALLBACK_DNS are unreachable. Not switching; this looks like a WAN outage. DNS is likely down for the whole house."
          _rc=1
        elif switch_to 1; then
          STATE=failed FAIL_N=0
          if unbound_answers; then _answers="yes"; else _answers="NOT YET (Unbound may still be starting; check \`drill @127.0.0.1 cloudflare.com\`)"; fi
          rm -f "$STATE_FILE.alert-switch"
          log "FAILOVER: all Mullvad resolvers down, $FALLBACK_DNS forwarder enabled (Unbound answering: $_answers)"
          slack "$ALERT_WEBHOOK" "${SIM}⚠️ *DNS FAILOVER ACTIVE*
All four Mullvad resolvers are unreachable. Unbound now also forwards to $FALLBACK_DNS.
❗ Privacy degraded: DNS queries are visible to Cloudflare.
Unbound answering: $_answers
Switches back by itself after $RECOVERY_THRESHOLD healthy minutes." || true
          slack "$LOG_WEBHOOK" "${SIM}DNS failover activated: all Mullvad resolvers down, $FALLBACK_DNS enabled" || true
        else
          log "FAILOVER FAILED: $FAIL"
          page switch "${SIM}🚨 *DNS FAILOVER FAILED* on opnsense: all four Mullvad resolvers are down, and enabling the $FALLBACK_DNS forwarder failed:
$FAIL
The house likely has no DNS. Retrying every minute."
          _rc=1
        fi
      fi
    fi
  fi

  write_state
  if [ "$_rc" -eq 0 ]; then
    resolve crash "✅ *DNS failover monitor* runs cleanly again on opnsense."
  fi
  return "$_rc"
}

main
