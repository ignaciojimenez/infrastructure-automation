#!/bin/sh
# check_edge_gate.sh — is the public Home Assistant hostname still closed to a
# client that holds no certificate?
# Managed by Ansible — do not edit manually.
#
#   check_edge_gate.sh https://ha.example.org
#
# WHY THIS EXISTS. The only thing between the internet and Home Assistant's
# login page is one Cloudflare WAF rule: block unless the TLS client
# certificate verified. That rule had a hole for nine months — a User-Agent
# exception that let anyone sending "Home Assistant" through (PER-135, closed
# 2026-11-02) — and nothing noticed, because nothing ever asked the edge from
# the outside. A second rule, a country allowlist, narrowed that hole but never
# reported it. This check is the report: every run it does what an attacker
# without a certificate would do, and pages if the edge lets it through.
#
# WHAT "CLOSED" MEANS, and why it is a string match rather than a status code.
# A request is refused only when Cloudflare answers 403 with its own block page
# ("Sorry, you have been blocked"). Home Assistant can never produce that page,
# so anything else proves the request got past the WAF:
#   * 200 on /, 401 on /api/  — HA itself answered. The gate is open.
#   * 5xx (502, 530, ...)      — the WAF let it through and the tunnel or HA
#                                failed behind it. Still open: the WAF runs
#                                before the origin is ever contacted.
#   * a 403 without the page   — something other than the WAF refused it, so
#                                the WAF did not. Treated as open.
# Captured from the real edge on 2026-11-30: 403, `server: cloudflare`, title
# "Attention Required! | Cloudflare", and the "Sorry, you have been blocked"
# heading. Firewall events attributed all nine test requests to the
# certificate rule, not the country rule.
#
# WHICH PATHS. The rule is host-wide, so one path would do — until someone adds
# an exception, and an exception is always for one path. The UA hole existed
# for the app, and the app's traffic is webhooks and the token endpoint. So the
# paths probed are the ones an exception would be written for.
#
# ⚠️ WHERE IT RUNS FROM MATTERS while the country rule exists. From an IP
# outside the allowlist the country rule would also return the block page, and
# a broken certificate rule would hide behind it. dockassist exits in NL
# (Cloudflare's trace said loc=NL on 2026-11-30), which is inside the list, so
# only the certificate rule can be the one refusing it.
#
# UNREACHABLE IS NOT OPEN. No HTTP answer at all (DNS, TLS, the uplink down)
# says nothing about the gate. It is reported on the run but pages only after
# three runs in a row, so a broken uplink does not make this check look like a
# security alert. Other checks own "the internet is down".
set -u

BASE="${1:-}"
STATE_FILE="${EDGE_GATE_STATE_FILE:-$HOME/.log/edge_gate_unreachable.count}"
UNREACHABLE_PAGE_AFTER=3
BLOCK_MARKER='Sorry, you have been blocked'
PATHS="/ /api/ /auth/token /api/webhook/edge-gate-canary"

if [ -z "$BASE" ]; then
    echo "❌ usage: check_edge_gate.sh https://<public hostname>"
    exit 1
fi
BASE="${BASE%/}"

WORK=$(mktemp -d) || { echo "❌ mktemp failed"; exit 1; }
trap 'rm -rf "$WORK"' EXIT

open=""
unreachable=""
closed=0
for p in $PATHS; do
    # No client certificate, no credentials: exactly what a stranger sends.
    # -k is NOT used: a TLS failure must count as unreachable, not as a pass.
    code=$(curl -s -m 15 -o "$WORK/body" -w '%{http_code}' "$BASE$p" 2>/dev/null)
    case "$code" in
        ''|000)
            unreachable="$unreachable $p"
            ;;
        403)
            if grep -q "$BLOCK_MARKER" "$WORK/body" 2>/dev/null; then
                closed=$((closed + 1))
            else
                open="$open $p=403-not-cloudflare-block"
            fi
            ;;
        *)
            open="$open $p=$code"
            ;;
    esac
done

if [ -n "$open" ]; then
    rm -f "$STATE_FILE"
    echo "🚨 EDGE GATE OPEN: $BASE answered a request that carried no client certificate:$open"
    echo "Anyone on the internet can reach Home Assistant's login. Check the Cloudflare WAF custom rules for ${BASE#https://} now."
    exit 1
fi

if [ -n "$unreachable" ]; then
    count=$(cat "$STATE_FILE" 2>/dev/null || echo 0)
    case "$count" in ''|*[!0-9]*) count=0 ;; esac
    count=$((count + 1))
    mkdir -p "$(dirname "$STATE_FILE")" 2>/dev/null
    echo "$count" > "$STATE_FILE"
    if [ "$count" -ge "$UNREACHABLE_PAGE_AFTER" ]; then
        echo "❌ cannot reach $BASE for $count runs in a row (no HTTP answer on:$unreachable) — whether the edge gate is closed is UNKNOWN"
        exit 1
    fi
    echo "⚠️ no HTTP answer from $BASE on:$unreachable ($count/$UNREACHABLE_PAGE_AFTER before paging); $closed path(s) refused as expected"
    exit 0
fi

rm -f "$STATE_FILE"
echo "✅ edge gate closed: all $closed paths refused by Cloudflare without a client certificate"
exit 0
