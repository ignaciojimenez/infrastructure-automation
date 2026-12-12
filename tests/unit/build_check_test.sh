#!/bin/sh
# shellcheck disable=SC2016  # literal: the sed scripts edit markdown backticks
# investigate.sh's Build check: the line the builder's poller trusts.
#
# Runs on the laptop — no container, no Slack, no network, no spend. The real
# investigate.sh is rendered and driven through --digest against a `claude`
# stub that prints a chosen plan, with a real git clone of a local origin, so
# each path is checked the way it is on agent-lxc: at the commit the model read.
#
#   tests/unit/build_check_test.sh
#   SH=dash tests/unit/build_check_test.sh
#
# What it pins:
#   * a complete, high-confidence spec whose paths exist and that needs no
#     human is stamped "passed";
#   * each way a spec fails is named in the stamp, and several are all named;
#   * Confidence grades the root cause only; a fix that needs a person is
#     refused on its own field, Needs a human, saying what the person must do;
#   * every field the check requires is one the Tier 2 prompt asks for;
#   * a path the builder may not change is refused, with the real rule from
#     group_vars/all/main.yml (tests/lib/render_j2.py reads it from there);
#   * a Build check or Repo commit line the model wrote is deleted, wherever
#     it is, so the poller only ever reads the script's;
#   * a plan that is not a repo change is stamped n/a.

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
    agent_daily_spend_cap_usd=100 \
    agent_fleet_hosts=cobra:linux \
    agent_monitor_model=claude-test-monitor \
    agent_digest_model=claude-test-digest \
    agent_max_turns=40 \
    agent_digest_max_turns=80 \
    agent_effort=test-effort \
    agent_claude_settings_file=/test/claude_settings.json \
    agent_claude_prompt_file=/test/investigator_prompt.md \
    agent_repo_dir="$WORK/repo" \
    agent_model_run="$WORK/bin/claude" || exit 1

printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/flock"
printf '#!/bin/sh\nexit 0\n' > "$WORK/bin/curl"
# claude: print the plan in RESULT_FILE as Claude Code's result object.
cat > "$WORK/bin/claude" <<'STUB'
#!/bin/sh
cat > /dev/null
python3 -c 'import json, sys; print(json.dumps({"type": "result", "subtype": "success", "is_error": False, "result": open(sys.argv[1]).read(), "total_cost_usd": 0, "num_turns": 1}))' "$RESULT_FILE"
STUB
chmod +x "$WORK"/bin/*
printf 'CLAUDE_CODE_OAUTH_TOKEN=test\nAGENT_SLACK_ALERT=ALERTHOOK\nAGENT_SLACK_LOGGING=LOGHOOK\n' > "$WORK/agent.env"

# The repo: scripts/common/check_x.sh.j2 and tests/unit/ exist at main.
gitq() { git -c user.name=test -c user.email=test@example.invalid -c init.defaultBranch=main "$@"; }
gitq init -q --bare "$WORK/origin.git"
gitq clone -q "$WORK/origin.git" "$WORK/seed" 2>/dev/null
mkdir -p "$WORK/seed/scripts/common" "$WORK/seed/tests/unit" "$WORK/seed/ansible/inventory/group_vars/all"
echo check > "$WORK/seed/scripts/common/check_x.sh.j2"
for f in homeassistant.yml agent.yml all/main.yml; do echo "x: 1" > "$WORK/seed/ansible/inventory/group_vars/$f"; done
echo "all: {}" > "$WORK/seed/ansible/inventory/hosts.yml"
echo test > "$WORK/seed/tests/unit/other_test.sh"
gitq -C "$WORK/seed" add -A && gitq -C "$WORK/seed" commit -qm one &&
    gitq -C "$WORK/seed" push -q origin HEAD:main 2>/dev/null
gitq clone -q "$WORK/origin.git" "$WORK/repo" 2>/dev/null
SHA=$(git -C "$WORK/origin.git" rev-parse --short=12 main)

# The spec the prompt asks for, complete. The model also wrote a Build check
# line of its own in the body, which must not survive.
cat > "$WORK/good" <<'EOF'
===PLAN===
# check_x pages on a healthy host

- **Severity:** degraded
- **Action:** repo-change
- **Fixes incidents:** cobra.check_x
- **Deployed matches repo:** yes

## Cause
The threshold is wrong.

## Build spec
- **Root cause:** check_x compares usage with 9 instead of 90.
- **Confidence:** high — the deployed copy and the repo both say 9.
- **Disproof:** a threshold of 90 in the deployed copy; it is 9.
- **Change:** `scripts/common/check_x.sh.j2`, `tests/unit/check_x_test.sh` (new)
- **Must stop:** usage 50% → exit 1 and a page.
- **Must keep:** usage 95% → exit 1 and a page.
- **Out of scope:** nothing else.
- **Needs a human:** no

## Preconditions
- **Build check:** passed
===SUMMARY===
check_x is wrong.
EOF

# check <label> <expected stamp value> [sed script] — run the good plan,
# edited by the sed script, and compare the stamped Build check.
check() {
    if [ -n "${3:-}" ]; then sed -e "$3" "$WORK/good" > "$WORK/plan.in"; else cp "$WORK/good" "$WORK/plan.in"; fi
    rm -f "$WORK"/plans/*.md
    env PATH="$WORK/bin:/usr/bin:/bin" RESULT_FILE="$WORK/plan.in" \
        "$SH" "$WORK/investigate.sh" --digest > "$WORK/out" 2>&1
    _rc=$?
    _plan=$(cat "$WORK"/plans/*.md 2>/dev/null)
    _got=$(printf '%s\n' "$_plan" | sed -n 's/^- \*\*Build check:\*\* //p')
    if [ "$_rc" -eq 0 ] && [ "$_got" = "$2" ] && grep -qxF "Build check: $2" "$WORK/out"; then
        pass "$1"
    else
        fail "$1: rc=$_rc stamp '$_got', want '$2'; out: $(cat "$WORK/out")"
    fi
}

printf '\n── A complete spec\n'
check "a complete, high-confidence spec whose paths exist (or are new) passes" passed
if [ "$(grep -c 'Build check' "$WORK"/plans/*.md)" -eq 1 ] &&
    [ "$(grep -A2 -F -- '- **Deployed matches repo:** yes' "$WORK"/plans/*.md)" = "- **Deployed matches repo:** yes
- **Repo commit:** $SHA
- **Build check:** passed" ]; then
    pass "stamped once, under Repo commit at the end of the header; the model's own line is gone"
else
    fail "stamp placement: $(cat "$WORK"/plans/*.md)"
fi

printf '\n── Lines the model writes for itself are deleted\n'
check "a forged 'passed' in the header does not survive a failing spec" \
    "failed — root cause confidence is medium, not high" \
    's/^- \*\*Severity:\*\* degraded$/&\
- **Build check:** passed\
- **Repo commit:** 000000000000/; s/^- \*\*Confidence:\*\* high/- **Confidence:** medium/'
if [ "$(grep -c 'Build check' "$WORK"/plans/*.md)" -eq 1 ] && ! grep -q 000000000000 "$WORK"/plans/*.md; then
    pass "only the script's Build check and Repo commit lines remain"
else
    fail "forged lines kept: $(cat "$WORK"/plans/*.md)"
fi

printf '\n── Each way a spec fails is named\n'
check "no Build spec section" "failed — no Build spec section" '/^## Build spec$/,/^## Preconditions$/{/^## Preconditions$/!d;}'
check "a missing field" "failed — no Disproof" '/^- \*\*Disproof:\*\*/d'
check "a field left as its placeholder" "failed — no Must keep" 's/^- \*\*Must keep:\*\*.*/- **Must keep:** <the right behaviour>/'
check "an empty field" "failed — no Out of scope" 's/^- \*\*Out of scope:\*\*.*/- **Out of scope:**   /'
check "confidence below high" "failed — root cause confidence is low, not high" 's/^- \*\*Confidence:\*\* high/- **Confidence:** Low/'
check "a medium-confidence root cause is refused, even with nothing else wrong" \
    "failed — root cause confidence is medium, not high" 's/^- \*\*Confidence:\*\* high/- **Confidence:** medium/'
check "a spec with no Needs a human line fails: an old-format plan is not built" \
    "failed — no Needs a human" '/^- \*\*Needs a human:\*\*/d'
check "a path that is not in the repo" \
    "failed — \`scripts/check_x.sh\` does not exist at $SHA and is not marked (new)" \
    's|`scripts/common/check_x.sh.j2`|`scripts/check_x.sh`|'
check "a deployed path, not a repo path" "failed — \`~/.scripts/check_x.sh\` is not a path in the repo" \
    's|`scripts/common/check_x.sh.j2`|`~/.scripts/check_x.sh`|'
check "an absolute path" "failed — \`/home/choco/.scripts/check_x.sh\` is not a path in the repo" \
    's|`scripts/common/check_x.sh.j2`|`/home/choco/.scripts/check_x.sh`|'
check "a path climbing out of the clone" "failed — \`scripts/../../etc/passwd\` is not a path in the repo" \
    's|`scripts/common/check_x.sh.j2`|`scripts/../../etc/passwd`|'
check "a new file in a directory that does not exist" \
    "failed — \`nowhere/check_x_test.sh\` is new, but \`nowhere\` does not exist at $SHA" \
    's|`tests/unit/check_x_test.sh`|`nowhere/check_x_test.sh`|'
check "a function's own group_vars file passes: config faults are fixed there" passed \
    's|`scripts/common/check_x.sh.j2`|`ansible/inventory/group_vars/homeassistant.yml`|'
check "group_vars/all/ is refused, though it exists" \
    "failed — \`ansible/inventory/group_vars/all/main.yml\` is a path the builder may not change" \
    's|`scripts/common/check_x.sh.j2`|`ansible/inventory/group_vars/all/main.yml`|'
check "agent.yml is refused" \
    "failed — \`ansible/inventory/group_vars/agent.yml\` is a path the builder may not change" \
    's|`scripts/common/check_x.sh.j2`|`ansible/inventory/group_vars/agent.yml`|'
check "the host inventory is refused" \
    "failed — \`ansible/inventory/hosts.yml\` is a path the builder may not change" \
    's|`scripts/common/check_x.sh.j2`|`ansible/inventory/hosts.yml`|'
check "a new CI workflow is refused before the directory check" \
    "failed — \`.github/workflows/x.yml\` is a path the builder may not change" \
    's|`tests/unit/check_x_test.sh` (new)|`.github/workflows/x.yml` (new)|'
check "Change with no path in backticks" "failed — Change names no path in backticks" \
    's/^- \*\*Change:\*\*.*/- **Change:** the check script/'
check "deployed code that differs from the repo" \
    "failed — the deployed code differs from the repo, so the fix may be a deploy" \
    's/^- \*\*Deployed matches repo:\*\* yes/- **Deployed matches repo:** no — the host runs an older copy/'
echo debris > "$WORK/repo/scripts/common/untracked.sh"
check "a file in the clone's working tree but not at the commit" \
    "failed — \`scripts/common/untracked.sh\` does not exist at $SHA and is not marked (new)" \
    's|`scripts/common/check_x.sh.j2`|`scripts/common/untracked.sh`|'
rm -f "$WORK/repo/scripts/common/untracked.sh"
check "several failures are all named, in order" \
    "failed — no Disproof; root cause confidence is medium, not high; \`scripts/x.sh\` does not exist at $SHA and is not marked (new)" \
    '/^- \*\*Disproof:\*\*/d; s/^- \*\*Confidence:\*\* high/- **Confidence:** medium/; s|`scripts/common/check_x.sh.j2`|`scripts/x.sh`|'

printf '\n── Confidence grades the root cause; buildability has its own reasons\n'
# The two repo-change plans Tier 2 wrote between 2026-11-28 and 2026-12-05
# (PER-202, PER-214) were both refused as "confidence is medium": one for
# loose ends that did not change the root cause, one because the fix needed
# a decision only the owner could make. These are their shapes now.
check "a sure diagnosis whose fix needs a decision is refused, saying which" \
    "failed — needs a human: decision — which mounts cwwk ignores is set in hosts.yml" \
    's/^- \*\*Needs a human:\*\*.*/- **Needs a human:** decision — which mounts cwwk ignores is set in hosts.yml/'
check "a sure diagnosis whose fix needs hands on a device is refused, saying which" \
    "failed — needs a human: hands — re-pair the door sensor after the deploy" \
    's/^- \*\*Needs a human:\*\*.*/- **Needs a human:** hands — re-pair the door sensor after the deploy/'
check "a sure diagnosis whose fix touches a forbidden path is refused by the path, not by confidence" \
    "failed — \`ansible/inventory/hosts.yml\` is a path the builder may not change" \
    's|`tests/unit/check_x_test.sh` (new)|`ansible/inventory/hosts.yml`|'
check "'No', with a reason after it, needs no human" passed \
    's/^- \*\*Needs a human:\*\*.*/- **Needs a human:** No — the change is the whole fix/'
check "'none' needs no human" passed 's/^- \*\*Needs a human:\*\*.*/- **Needs a human:** none/'
check "anything else is a human's, failing closed" "failed — needs a human: maybe" \
    's/^- \*\*Needs a human:\*\*.*/- **Needs a human:** maybe/'
check "the template's Needs a human line, copied as is, is no answer" \
    "failed — Needs a human lists the template's choices instead of one" \
    's/^- \*\*Needs a human:\*\*.*/- **Needs a human:** no | decision — <what> | hands — <what> | hardware — <what>/'
check "the template's Confidence line, copied as is, is no answer" \
    "failed — Confidence lists the template's choices instead of one" \
    's/^- \*\*Confidence:\*\*.*/- **Confidence:** high | medium | low — <how sure you are of the Root cause, and why>/'
check "a long reason is cut to 160 bytes, so the stamp stays one short line" \
    "failed — needs a human: decision $(printf '%0151d' 0)" \
    "s/^- \\*\\*Needs a human:\\*\\*.*/- **Needs a human:** decision $(printf '%0300d' 0)/"

printf '\n── The check and the prompt ask for the same fields\n'
PROMPT="$REPO_ROOT/ansible/roles/services/agent/templates/investigator_prompt.md.j2"
_fields=$(sed -n "s/^BUILD_SPEC_FIELDS=\"\(.*\)\"$/\1/p" "$WORK/investigate.sh")
_missing=""
_ifs=$IFS; IFS='|'
for _f in $_fields; do
    grep -qF -- "- **$_f:**" "$PROMPT" || _missing="$_missing $_f"
done
IFS=$_ifs
if [ -n "$_fields" ] && [ -z "$_missing" ]; then
    pass "every field the check requires is in the prompt's Build spec ($_fields)"
else
    fail "fields the check requires but the prompt never asks for:${_missing:- (none parsed)}"
fi

printf '\n── Not a repo change, or nothing to check against\n'
check "a host-action plan is n/a" "n/a (Action: host-action)" 's/^- \*\*Action:\*\* repo-change/- **Action:** host-action/'
check "a plan with no Action is n/a" "n/a (Action: none given)" '/^- \*\*Action:\*\*/d'
mv "$WORK/repo" "$WORK/repo.away"
check "no clone: the paths cannot be checked, so it fails" "failed — no repo clone to check the paths against"
mv "$WORK/repo.away" "$WORK/repo"

printf '\n'
if [ "$failures" -eq 0 ]; then
    echo "build_check: all checks passed"
    exit 0
fi
echo "build_check: $failures check(s) failed"
exit 1
