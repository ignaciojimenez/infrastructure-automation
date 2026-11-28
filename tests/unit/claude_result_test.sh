#!/bin/sh
# investigate.sh against Claude Code's result JSON (PER-201).
#
# Runs on the laptop — no container, no Slack, no network, no spend. The real
# investigate.sh is rendered and driven through --digest, the one mode that
# needs no fixture, against a `claude` stub that prints a chosen result.
#
#   tests/unit/claude_result_test.sh
#   SH=dash tests/unit/claude_result_test.sh
#
# What it pins:
#   * the flags that make the run safe headless are passed, every time;
#   * the prompt reaches claude on stdin, never argv;
#   * the digest runs on its own model, at agent_effort;
#   * a run that ends badly still records what it used (max turns, a refused
#     request), and the alert says why it failed;
#   * a result that is not JSON, and a timeout, are failures, not empty plans;
#   * the repo clone is moved to origin/main before each run, the prompt names
#     the commit, the plan is stamped with it, and a failed refresh or a
#     missing clone is said so and does not stop the run (real git, against a
#     local bare origin).

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TEMPLATE=${TEMPLATE:-"$REPO_ROOT/scripts/services/agent/investigate.sh.j2"}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SH=${SH:-sh}

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

AGENT_DIR="$WORK/agent"
mkdir -p "$AGENT_DIR" "$WORK/bin" "$WORK/plans"

python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TEMPLATE" "$WORK/investigate.sh" \
    agent_env_file="$WORK/agent.env" \
    agent_incident_subjects_py="$REPO_ROOT/scripts/services/agent/incident_subjects.py" \
    agent_state_dir="$AGENT_DIR" \
    agent_plans_dir="$WORK/plans" \
    agent_failure_alert_cooldown_seconds=21600 \
    agent_run_timeout_seconds=600 \
    agent_slack_channel=C_TEST \
    agent_slack_max_per_run=3 \
    agent_incident_quiet_hours=26 \
    agent_incident_max_age_days=7 \
    agent_daily_spend_cap_usd=2.00 \
    agent_fleet_hosts=cobra:linux,cwwk:proxmox \
    agent_monitor_model=claude-test-monitor \
    agent_digest_model=claude-test-digest \
    agent_max_turns=40 \
    agent_digest_max_turns=80 \
    agent_effort=test-effort \
    agent_claude_settings_file=/test/claude_settings.json \
    agent_claude_prompt_file=/test/investigator_prompt.md \
    agent_repo_dir="$WORK/repo" \
    agent_model_run="$WORK/bin/claude" || exit 1

# ── Stubs ──────────────────────────────────────────────────────────────────
printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/flock"
# curl: every Slack post lands in posts/<webhook>, one payload per line.
cat > "$WORK/bin/curl" <<'STUB'
#!/bin/sh
url=""; data=""
while [ $# -gt 0 ]; do
    case "$1" in
        https://*) url="$1" ;;
        -d) shift; data="$1" ;;
    esac
    shift
done
mkdir -p "$WORK/posts"
printf '%s\n' "$data" >> "$WORK/posts/$(basename "$url")"
STUB
# claude: record argv and stdin, print RESULT_FILE, exit FAKE_RC.
cat > "$WORK/bin/claude" <<'STUB'
#!/bin/sh
printf '%s\n' "$@" > "$WORK/claude.args"
cat > "$WORK/claude.stdin"
[ -n "${FAKE_STDERR:-}" ] && printf '%s\n' "$FAKE_STDERR" >&2
cat "$RESULT_FILE"
exit "${FAKE_RC:-0}"
STUB
chmod +x "$WORK"/bin/*

# The repo: a bare origin with one commit on main, and the clone Tier 2 reads.
gitq() { git -c user.name=test -c user.email=test@example.invalid -c init.defaultBranch=main "$@"; }
gitq init -q --bare "$WORK/origin.git"
gitq clone -q "$WORK/origin.git" "$WORK/seed" 2>/dev/null
echo one > "$WORK/seed/f" && gitq -C "$WORK/seed" add f && gitq -C "$WORK/seed" commit -qm one &&
    gitq -C "$WORK/seed" push -q origin HEAD:main 2>/dev/null
gitq clone -q "$WORK/origin.git" "$WORK/repo" 2>/dev/null
origin_head() { git -C "$WORK/origin.git" rev-parse --short=12 main; }

printf 'CLAUDE_CODE_OAUTH_TOKEN=test\nAGENT_SLACK_ALERT=ALERTHOOK\nAGENT_SLACK_LOGGING=LOGHOOK\n' > "$WORK/agent.env"

# result <subtype> <is_error> <cost> <text> [denials] — a result object.
result() {
    python3 -c '
import json, sys
sub, err, cost, text = sys.argv[1:5]
den = int(sys.argv[5]) if len(sys.argv) > 5 else 0
print(json.dumps({"type": "result", "subtype": sub, "is_error": err == "true",
                  "result": text, "total_cost_usd": float(cost), "num_turns": 3,
                  "permission_denials": [{"tool_name": "Bash"}] * den}))
' "$@" > "$WORK/result.json"
}

PLAN_TEXT='===PLAN===
# Fleet healthy

- **Severity:** non-issue
===SUMMARY===
All quiet this week.'

ledger() { cat "$AGENT_DIR/spend/$(date -u +%Y-%m-%d)" 2>/dev/null || echo none; }

run() {
    rm -rf "$WORK/posts" "$WORK/claude.args" "$WORK/claude.stdin" "$AGENT_DIR/.last_failure_alert"
    env PATH="$WORK/bin:/usr/bin:/bin" WORK="$WORK" RESULT_FILE="$WORK/result.json" "$@" \
        "$SH" "$WORK/investigate.sh" --digest > "$WORK/out" 2>&1
    RC=$?
}

printf '\n── A successful digest\n'
result success false 0.4321 "$PLAN_TEXT" 2
run
if [ "$RC" -eq 0 ]; then pass "exit 0"; else fail "rc=$RC: $(cat "$WORK/out")"; fi
for flag in -p --restricted --strict-mcp-config --no-session-persistence; do
    if grep -qx -- "$flag" "$WORK/claude.args" 2>/dev/null; then
        pass "passes $flag"
    else
        fail "missing $flag in: $(tr '\n' ' ' < "$WORK/claude.args")"
    fi
done
args=$(tr '\n' ' ' < "$WORK/claude.args")
for pair in "--output-format json" "--tools Bash,Read,Grep,Glob" '--mcp-config {"mcpServers":{}}' \
    "--settings /test/claude_settings.json" "--system-prompt-file /test/investigator_prompt.md" \
    "--permission-mode dontAsk" "--permission-prompts none" "--max-turns 80" \
    "--model claude-test-digest" "--effort test-effort"; do
    case "$args" in
        *"$pair "*) pass "passes $pair" ;;
        *) fail "missing '$pair' in: $args" ;;
    esac
done
if grep -q 'weekly fleet health digest' "$WORK/claude.stdin" 2>/dev/null &&
    ! grep -q 'weekly fleet health digest' "$WORK/claude.args"; then
    pass "the prompt arrives on stdin, not in argv"
else
    fail "prompt not on stdin"
fi
plan=""
for f in "$WORK"/plans/*.md; do [ -f "$f" ] && plan="$f" && break; done
if [ -n "$plan" ] && grep -q '^# Fleet healthy' "$plan"; then
    pass "the plan is written ($(basename "$plan"))"
else
    fail "no plan file in $WORK/plans"
fi
if grep -q 'All quiet this week' "$WORK/posts/LOGHOOK" 2>/dev/null &&
    grep -qF "(usage ~\$0.4321 at API prices)" "$WORK/posts/LOGHOOK"; then
    pass "summary and usage at API prices posted to #home-logging"
else
    fail "logging post: $(cat "$WORK/posts/LOGHOOK" 2>/dev/null)"
fi
if [ "$(ledger)" = "0.4321" ]; then pass "ledger records 0.4321"; else fail "ledger: $(ledger)"; fi
if grep -q "permission denials this run: 2" "$WORK/out" && grep -q "model run: claude-test-digest, success, 3 of 80 turns" "$WORK/out"; then
    pass "refused tool calls and the turn count are logged"
else
    fail "denials not logged: $(cat "$WORK/out")"
fi

sha=$(origin_head)
if head -1 "$WORK/claude.stdin" | grep -qF "cloned at $WORK/repo (your working directory), main at commit $sha." &&
    ! head -1 "$WORK/claude.stdin" | grep -q Warning; then
    pass "the prompt opens with the clone and its commit ($sha)"
else
    fail "prompt head: $(head -1 "$WORK/claude.stdin")"
fi
if [ "$(sed -n 3,4p "$plan")" = "- **Severity:** non-issue
- **Repo commit:** $sha" ]; then
    pass "the plan is stamped with the commit, at the end of its header list"
else
    fail "plan: $(cat "$plan")"
fi

printf '\n── Max turns: a failure that still records what it used\n'
result error_max_turns true 0.5000 ""
run FAKE_RC=1
if [ "$RC" -ne 0 ]; then pass "non-zero exit"; else fail "rc=0 on max turns"; fi
if [ "$(ledger)" = "0.9321" ]; then pass "ledger adds the failed run's 0.5000"; else fail "ledger: $(ledger)"; fi
if grep -q 'error_max_turns' "$WORK/posts/ALERTHOOK" 2>/dev/null; then
    pass "the #home-alerts warning names error_max_turns"
else
    fail "alert: $(cat "$WORK/posts/ALERTHOOK" 2>/dev/null)"
fi
if [ ! -e "$WORK/posts/LOGHOOK" ]; then pass "no digest posted"; else fail "posted a digest on failure"; fi

printf '\n── An error marked only by is_error (a refused or rate-limited request)\n'
result success true 0 "Claude usage limit reached. Resets 3pm."
run FAKE_RC=1
if [ "$RC" -ne 0 ] && grep -q 'usage limit reached' "$WORK/posts/ALERTHOOK" 2>/dev/null; then
    pass "a failure, and the alert quotes why"
else
    fail "rc=$RC alert: $(cat "$WORK/posts/ALERTHOOK" 2>/dev/null)"
fi

printf '\n── No JSON at all\n'
printf 'Error: something broke\n' > "$WORK/result.json"
run FAKE_RC=1 FAKE_STDERR='claude: fatal'
if [ "$RC" -ne 0 ] && grep -q 'no result JSON' "$WORK/out" && grep -q 'claude: fatal' "$WORK/out"; then
    pass "a failure that quotes stderr and stdout"
else
    fail "rc=$RC out: $(cat "$WORK/out")"
fi
if [ "$(ledger)" = "0.9321" ]; then pass "ledger unchanged"; else fail "ledger: $(ledger)"; fi

printf '\n── Exit 0 with JSON but no text\n'
result success false 0.0100 "   "
run
if [ "$RC" -ne 0 ] && grep -q 'produced no text' "$WORK/out"; then
    pass "an empty result is a failure, not an empty plan"
else
    fail "rc=$RC out: $(cat "$WORK/out")"
fi

printf '\n── The launcher'"'"'s time limit\n'
result success false 0 "$PLAN_TEXT"
run FAKE_RC=124
if [ "$RC" -eq 124 ] && grep -q 'timed out after 600s' "$WORK/out"; then
    pass "124 is reported as a timeout"
else
    fail "rc=$RC out: $(cat "$WORK/out")"
fi

printf '\n── The repo clone\n'
# A plan as the prompt asks for it: the stamp goes between the header list
# and the body.
result success false 0 '===PLAN===
# check_x pages on a healthy host

- **Severity:** degraded
- **Action:** repo-change
- **Fixes incidents:** cobra.check_x
- **Deployed matches repo:** yes

## What is wrong
- **Not a header:** a list in the body.
===SUMMARY===
check_x is wrong.'
echo two > "$WORK/seed/f" && gitq -C "$WORK/seed" commit -qam two && gitq -C "$WORK/seed" push -q origin HEAD:main 2>/dev/null
rm -f "$WORK"/plans/*.md
run
sha=$(origin_head)
if [ "$(git -C "$WORK/repo" rev-parse --short=12 HEAD)" = "$sha" ] &&
    [ "$(grep -A3 -F -- '- **Deployed matches repo:** yes' "$WORK"/plans/*.md)" = "- **Deployed matches repo:** yes
- **Repo commit:** $sha
- **Build check:** failed — no Build spec section" ] && [ "$(grep -c 'Repo commit' "$WORK"/plans/*.md)" -eq 1 ]; then
    pass "a new commit on main is fetched before the run, and stamped once, before the body ($sha)"
else
    fail "clone at $(git -C "$WORK/repo" rev-parse --short=12 HEAD), origin $sha, plan: $(cat "$WORK"/plans/*.md)"
fi

git -C "$WORK/repo" remote set-url origin "$WORK/nowhere.git"
rm -f "$WORK"/plans/*.md
run
if [ "$RC" -eq 0 ] && grep -q 'WARN: repo clone: refresh failed' "$WORK/out" &&
    head -1 "$WORK/claude.stdin" | grep -qF "main at commit $sha. Warning: refresh failed, may be behind main" &&
    grep -qF -- "- **Repo commit:** $sha (refresh failed, may be behind main" "$WORK"/plans/*.md; then
    pass "a failed refresh still runs, and the log, prompt and stamp all say so"
else
    fail "rc=$RC out: $(cat "$WORK/out") stdin: $(head -1 "$WORK/claude.stdin")"
fi

mv "$WORK/repo" "$WORK/repo.away"
rm -f "$WORK"/plans/*.md
run
if [ "$RC" -eq 0 ] && head -1 "$WORK/claude.stdin" | grep -qF "Repo: no clone is available this run (no clone at $WORK/repo)" &&
    grep -qxF -- "- **Repo commit:** none (no clone at $WORK/repo)" "$WORK"/plans/*.md; then
    pass "no clone: the run goes ahead, and the prompt and stamp say there is none"
else
    fail "rc=$RC stdin: $(head -1 "$WORK/claude.stdin") plan: $(cat "$WORK"/plans/*.md)"
fi
mv "$WORK/repo.away" "$WORK/repo"

printf '\n'
if [ "$failures" -eq 0 ]; then
    echo "claude_result: all checks passed"
    exit 0
fi
echo "claude_result: $failures check(s) failed"
exit 1
