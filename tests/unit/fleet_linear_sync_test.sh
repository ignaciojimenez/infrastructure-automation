#!/bin/sh
# fleet_linear_sync.sh against a stateful fake Linear (PER-85 part 1).
#
# Runs on the laptop: no network, no token, no spend. The real template is
# rendered and run as-is; only curl is replaced (tests/lib/fake_linear_curl.py)
# and the clock is injected, so a 24 h close takes seconds to prove.
#
#   tests/unit/fleet_linear_sync_test.sh
#   SH=dash tests/unit/fleet_linear_sync_test.sh
#
# Every "nothing happened" below is paired with the case that must act: an
# absence the filer ignores and an absence it closes on differ by one fact
# (was the host observed?), and both are forced.

set -u

CDPATH=''
REPO_ROOT=$(cd -- "$(dirname -- "$0")/../.." && pwd)
TEMPLATE="$REPO_ROOT/scripts/services/agent/fleet_linear_sync.sh.j2"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SH=${SH:-sh}

failures=0
pass() { printf '   ✓ %s\n' "$1"; }
fail() { printf '   ✗ %s\n' "$1"; failures=$((failures + 1)); }

AGENT_DIR="$WORK/agent"
mkdir -p "$AGENT_DIR/incidents" "$AGENT_DIR/plans" "$WORK/bin" "$WORK/state"
TOKEN="lin_api_UNITTESTSECRET"
printf 'Authorization: %s\n' "$TOKEN" > "$WORK/auth.header"
HOUR=3600
CLOSE=$((24 * HOUR))
URL_BASE="https://example.invalid/AGENT_LXC.md?incident="

python3 "$REPO_ROOT/tests/lib/render_j2.py" "$TEMPLATE" "$WORK/sync.sh" \
    agent_state_dir="$AGENT_DIR" \
    agent_incident_subjects_py="$REPO_ROOT/scripts/services/agent/incident_subjects.py" \
    agent_incident_quiet_hours=26 \
    agent_linear_auth_file="$WORK/auth.header" \
    agent_linear_state_dir="$WORK/state" \
    agent_linear_endpoint="https://api.linear.invalid/graphql" \
    agent_linear_team_id=team-per \
    agent_linear_project_id=proj-fleet \
    agent_linear_todo_state_id=state-todo \
    agent_linear_done_state_id=state-done \
    agent_linear_in_review_state_id=state-in-review \
    agent_linear_fleet_label_id=label-fleet \
    agent_linear_broken_label_id=label-broken \
    agent_linear_builder_label_id=label-builder \
    agent_linear_needs_laptop_label_id=label-laptop \
    agent_linear_needs_hands_label_id=label-hands \
    agent_linear_needs_decision_label_id=label-decision \
    agent_linear_unexplained_after_hours=24 \
    agent_env_file="$WORK/agent.env" \
    agent_linear_incident_url_base="$URL_BASE" \
    agent_linear_close_after_seconds="$CLOSE" \
    agent_linear_stale_after_seconds=7200 \
    agent_builder_pulls_url="https://api.github.invalid/repos/o/r/pulls" \
    agent_builder_login=ignaciojimenez-builder \
    agent_builder_repo=o/r \
    agent_builder_merged_grace_hours=6 \
    agent_builder_suspect_window_hours=24 \
    agent_builder_monitoring_tag_hosts="proxmox:cwwk opnsense:opnsense" || exit 1

cp "$REPO_ROOT/tests/lib/fake_linear_curl.py" "$WORK/bin/curl"
chmod +x "$WORK/bin/curl"

export FAKE_LINEAR_DB="$WORK/db.json"
export FAKE_LINEAR_LOG="$WORK/ops.log"
export FAKE_LINEAR_ARGV="$WORK/argv.log"
: > "$FAKE_LINEAR_LOG"
: > "$FAKE_LINEAR_ARGV"

T0=1760000000

# sweep <epoch> <observed hosts, space-separated> [finding ...]
sweep() {
    _ts=$1 _obs=$2
    shift 2
    {
        printf '{"timestamp_epoch": %s, "observed": [' "$_ts"
        _sep=""
        for _h in $_obs; do printf '%s"%s"' "$_sep" "$_h"; _sep=","; done
        printf '], "findings": ['
        _sep=""
        for _f in "$@"; do printf '%s"%s"' "$_sep" "$_f"; _sep=","; done
        printf ']}\n'
    } > "$AGENT_DIR/sweep_state.json"
}

# run <now> — the filer as cron runs it, with the fake on PATH.
run() {
    : > "$FAKE_LINEAR_LOG"
    FLEET_LINEAR_NOW=$1 PATH="$WORK/bin:$PATH" "$SH" "$WORK/sync.sh" > "$WORK/out" 2>&1
    RC=$?
}

ops() { grep -c "^$1 " "$FAKE_LINEAR_LOG" 2>/dev/null || true; }
issues_total() { python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["issues"]))' "$FAKE_LINEAR_DB"; }
issue_state() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][int(sys.argv[2])]["state_type"])' "$FAKE_LINEAR_DB" "$1"; }
comments_of() { python3 -c 'import json,sys; print("\n---\n".join(json.load(open(sys.argv[1]))["issues"][int(sys.argv[2])]["comments"]))' "$FAKE_LINEAR_DB" "$1"; }

ALL="cobra dockassist hifipi vinylstreamer unifi cwwk opnsense"
DISK="cobra: disk usage 91% (threshold 85%)"
KEY=cobra.disk-usage-threshold   # what incident_subjects.py derives from that wording

printf '\n── Tier 1 finding -> exactly one agent/fleet issue\n'

sweep "$T0" "$ALL" "$DISK"
run "$T0"
if [ "$RC" -eq 0 ] && [ "$(ops issueCreate)" = 1 ] && [ "$(issues_total)" = 1 ]; then
    pass "a new finding opens one issue"
else
    fail "expected one issueCreate (rc=$RC, creates=$(ops issueCreate)): $(cat "$WORK/out")"
fi
shape=$(python3 -c '
import json, sys
i = json.load(open(sys.argv[1]))["issues"][0]
a = i["attachments"]
print(i["title"], "|", sorted(i["labelIds"]), i["stateId"], i["projectId"], i["teamId"], "|",
      [x["url"] for x in a], [x["subtitle"] for x in a])
' "$FAKE_LINEAR_DB")
case "$shape" in
    "$KEY: disk usage 91% (threshold 85%) | ['label-broken', 'label-fleet'] state-todo proj-fleet team-per | ['${URL_BASE}$KEY'] ['fleet incident']")
        pass "titled by key, agent/fleet + kind/broken, Todo in Fleet, identity marker planted" ;;
    *) fail "issue shape: $shape" ;;
esac

printf '\n── The same fault on the next sweep adds nothing\n'

sweep $((T0 + HOUR)) "$ALL" "$DISK"
run $((T0 + HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops issueCreate)" = 0 ] && [ "$(issues_total)" = 1 ] &&
   [ "$(ops attachmentCreate)" = 0 ] && [ "$(ops commentCreate)" = 0 ]; then
    pass "second sweep: no second issue, and no write at all (no churn)"
else
    fail "second sweep wrote: $(cat "$FAKE_LINEAR_LOG")"
fi

# A finding that keys to the same incident through different words (a reminder,
# a re-wording) joins it rather than opening a sibling.
sweep $((T0 + 2 * HOUR)) "$ALL" "cobra: disk usage 93% (threshold 85%)"
run $((T0 + 2 * HOUR))
if [ "$(ops issueCreate)" = 0 ]; then pass "a re-worded finding with the same key joins the issue"; else fail "re-worded finding opened another issue"; fi

printf '\n── Tier 2 plan lands as a comment, once\n'

printf '# Cobra root disk filling\n\nCause: plex transcode cache.\n' > "$AGENT_DIR/plans/2026-10-11-cobra-disk.md"
printf '%s %s %s\n' "$T0" "$T0" "$AGENT_DIR/plans/2026-10-11-cobra-disk.md" > "$AGENT_DIR/incidents/$KEY"
sweep $((T0 + 3 * HOUR)) "$ALL" "$DISK"
run $((T0 + 3 * HOUR))
if [ "$(ops commentCreate)" = 1 ] && comments_of 0 | grep -q "plex transcode cache"; then
    pass "the plan investigate.sh recorded for the key is posted to its issue"
else
    fail "plan not posted: $(cat "$FAKE_LINEAR_LOG") / $(cat "$WORK/out")"
fi
run $((T0 + 3 * HOUR))
if [ "$(ops commentCreate)" = 0 ]; then pass "the same plan is not posted twice"; else fail "plan re-posted"; fi
printf '# Second look\n\nCause: revised.\n' > "$AGENT_DIR/plans/2026-10-12-cobra-disk.md"
printf '%s %s %s\n' "$T0" "$T0" "$AGENT_DIR/plans/2026-10-12-cobra-disk.md" > "$AGENT_DIR/incidents/$KEY"
run $((T0 + 3 * HOUR))
if [ "$(ops commentCreate)" = 1 ]; then pass "a re-investigation (new plan file) is posted"; else fail "new plan not posted"; fi

printf '\n── Absence on an UNOBSERVED host proves nothing\n'

# cobra goes dark: its disk finding vanishes because cobra was not probed.
sweep $((T0 + 4 * HOUR)) "dockassist hifipi vinylstreamer unifi cwwk opnsense" \
    "cobra: UNREACHABLE — no response at all (host down, or off the network)"
run $((T0 + 4 * HOUR))
marks=$(grep -c 'absent_since' "$FAKE_LINEAR_LOG" || true)
if [ "$marks" = 0 ] && grep -q "$KEY: cobra not observed" "$WORK/out" &&
   [ "$(ops issueCreate)" = 1 ]; then
    pass "the disk issue left alone while cobra is dark; cobra.reachability opened"
else
    fail "unobserved absence acted on: $(cat "$FAKE_LINEAR_LOG")"
fi

printf '\n── Observed absence closes after the window, not before\n'

# cobra back, disk fine: both cobra issues are now observed-absent.
sweep $((T0 + 5 * HOUR)) "$ALL"
run $((T0 + 5 * HOUR))
if [ "$(grep -c 'absent_since' "$FAKE_LINEAR_LOG")" = 2 ]; then pass "both cobra issues marked absent"; else fail "absence marks: $(cat "$FAKE_LINEAR_LOG")"; fi

sweep $((T0 + 5 * HOUR + CLOSE - 1)) "$ALL"
run $((T0 + 5 * HOUR + CLOSE - 1))
if [ "$(ops issueUpdate)" = 0 ] && [ "$(issue_state 0)" = unstarted ]; then
    pass "one second short of the window: still open"
else
    fail "closed early: $(cat "$FAKE_LINEAR_LOG")"
fi

# Back for one sweep inside the window: the mark is cleared, the clock restarts.
sweep $((T0 + 6 * HOUR)) "$ALL" "$DISK"
run $((T0 + 6 * HOUR))
if grep -q '^attachmentCreate PER-901 {}$' "$FAKE_LINEAR_LOG" && [ "$(ops issueCreate)" = 0 ]; then
    pass "a recurrence inside the window clears the mark on the SAME issue"
else
    fail "recurrence: $(cat "$FAKE_LINEAR_LOG")"
fi
sweep $((T0 + 7 * HOUR)) "$ALL"
run $((T0 + 7 * HOUR))
sweep $((T0 + 7 * HOUR + CLOSE)) "$ALL"
run $((T0 + 7 * HOUR + CLOSE))
if [ "$(issue_state 0)" = completed ] && comments_of 0 | grep -q "Closed by agent-lxc fleet sweep — absent for 24h"; then
    pass "absent for the full window on observed sweeps: closed, with the reason as a comment"
else
    fail "not closed: state=$(issue_state 0) $(cat "$FAKE_LINEAR_LOG")"
fi

printf '\n── A fault that returns after close gets a new issue\n'

sweep $((T0 + 8 * HOUR + CLOSE)) "$ALL" "$DISK"
run $((T0 + 8 * HOUR + CLOSE))
if [ "$(ops issueCreate)" = 1 ]; then pass "closed issue is not reopened; a fresh one is filed"; else fail "recurrence after close: $(cat "$FAKE_LINEAR_LOG")"; fi

printf '\n── Refusals: each must fail loudly and write nothing\n'

sweep $((T0 + 8 * HOUR + CLOSE)) "$ALL" "$DISK"
run $((T0 + 8 * HOUR + CLOSE + 7201))
if [ "$RC" -ne 0 ] && [ ! -s "$FAKE_LINEAR_LOG" ] && grep -q "Tier 1 has stopped writing it" "$WORK/out"; then pass "stale sweep state: non-zero, no API call"; else fail "stale state: rc=$RC $(cat "$WORK/out")"; fi

sweep $((T0 + 9 * HOUR + CLOSE)) "$ALL" "cwwk: zpool rpool is DEGRADED"
FAKE_LINEAR_MORE=1; export FAKE_LINEAR_MORE
run $((T0 + 9 * HOUR + CLOSE))
unset FAKE_LINEAR_MORE
if [ "$RC" -ne 0 ] && [ "$(ops issueCreate)" = 0 ]; then pass "partial issue list: refuses before writing"; else fail "partial view acted on: rc=$RC $(cat "$FAKE_LINEAR_LOG")"; fi

FAKE_LINEAR_FAIL=issueCreate; export FAKE_LINEAR_FAIL
run $((T0 + 9 * HOUR + CLOSE))
if [ "$RC" -ne 0 ] && grep -q "Linear refused" "$WORK/out"; then pass "a GraphQL error exits non-zero (the wrapper pages)"; else fail "GraphQL error swallowed: rc=$RC $(cat "$WORK/out")"; fi

FAKE_LINEAR_FAIL=attachmentCreate
run $((T0 + 9 * HOUR + CLOSE))
unset FAKE_LINEAR_FAIL
if [ "$RC" -ne 0 ] && grep -q "next run will open a duplicate" "$WORK/out"; then pass "an issue opened without its marker is reported, not ignored"; else fail "marker failure swallowed: rc=$RC $(cat "$WORK/out")"; fi

mv "$WORK/auth.header" "$WORK/auth.off"
run $((T0 + 9 * HOUR + CLOSE))
if [ "$RC" -ne 0 ] && [ ! -s "$FAKE_LINEAR_LOG" ]; then pass "no credential: non-zero, no API call"; else fail "ran without a credential: rc=$RC"; fi
mv "$WORK/auth.off" "$WORK/auth.header"

sweep $((T0 + 9 * HOUR + CLOSE)) "$ALL" "garbage-without-host-separator"
run $((T0 + 9 * HOUR + CLOSE))
if [ "$RC" -ne 0 ] && grep -q "none keyed" "$WORK/out"; then pass "findings that key to nothing fail, not read as healthy"; else fail "unkeyed findings: rc=$RC $(cat "$WORK/out")"; fi

printf '\n── The builder'"'"'s draft PRs reach their issue, once each\n'

# Fresh state: one open issue for the disk finding, nothing posted yet.
rm -f "$FAKE_LINEAR_DB"; rm -rf "$WORK/state"; mkdir -p "$WORK/state"
sweep "$T0" "$ALL" "$DISK"
run "$T0"
REF=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["identifier"])' "$FAKE_LINEAR_DB")
pr() {  # pr <number> <head ref> <login> <repo> <title> [merged_at ISO]
    printf '{"html_url":"https://github.com/o/r/pull/%s","title":"%s","user":{"login":"%s"},"head":{"ref":"%s","repo":{"full_name":"%s"}},"merged_at":%s}' \
        "$1" "$5" "$3" "$2" "$4" "$(if [ -n "${6:-}" ]; then printf '"%s"' "$6"; else printf null; fi)"
}
BR="builder/fleet-${REF#*-}"   # the builder never puts PER-<n> in a branch (TODO 50)
{
    printf '['
    pr 7 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): fix the threshold"; printf ','
    pr 8 "$BR" mallory mallory/r "fix(fleet#${REF#*-}): from a fork"; printf ','
    pr 9 "$BR" mallory o/r "fix(fleet#${REF#*-}): wrong author"; printf ','
    pr 10 "builder/fleet-1" ignaciojimenez-builder o/r "fix(fleet#1): another issue"; printf ','
    pr 12 "builder/$REF" ignaciojimenez-builder o/r "fix($REF): the old branch name"
    printf ']'
} > "$WORK/pulls.json"
export FAKE_GITHUB_PULLS="$WORK/pulls.json"
sweep $((T0 + HOUR)) "$ALL" "$DISK"
run $((T0 + HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops commentCreate)" = 1 ] &&
   comments_of 0 | grep -q "Builder opened a draft PR.*https://github.com/o/r/pull/7$"; then
    pass "the builder's PR is commented on its issue"
else
    fail "PR not posted: rc=$RC $(cat "$FAKE_LINEAR_LOG") / $(cat "$WORK/out")"
fi
if ! comments_of 0 | grep -q -e "pull/8" -e "pull/9" -e "pull/10" -e "pull/12"; then
    pass "a fork, another author, another issue's branch, or a PER-<n> branch is ignored"
else
    fail "believed a PR it should not have: $(comments_of 0)"
fi
if grep -q "^github GET no-credential$" "$FAKE_LINEAR_LOG"; then
    pass "the GitHub read carries no credential (the Linear key never goes to GitHub)"
else
    fail "GitHub read: $(grep github "$FAKE_LINEAR_LOG")"
fi
sweep $((T0 + 2 * HOUR)) "$ALL" "$DISK"
run $((T0 + 2 * HOUR))
if [ "$(ops commentCreate)" = 0 ]; then pass "the same PR is not posted twice"; else fail "PR re-posted"; fi
{
    printf '['
    pr 11 "$BR" ignaciojimenez-builder o/r "[hand-back] fleet#${REF#*-}: no fix passed the unit tests and the rig"; printf ','
    pr 7 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): fix the threshold"
    printf ']'
} > "$WORK/pulls.json"
sweep $((T0 + 3 * HOUR)) "$ALL" "$DISK"
run $((T0 + 3 * HOUR))
if [ "$(ops commentCreate)" = 1 ] && comments_of 0 | grep -q "Builder handed this back.*pull/11$"; then
    pass "a hand-back is commented as a hand-back"
else
    fail "hand-back: $(cat "$FAKE_LINEAR_LOG")"
fi
FAKE_GITHUB_FAIL=1; export FAKE_GITHUB_FAIL
sweep $((T0 + 4 * HOUR)) "$ALL" "$DISK"
run $((T0 + 4 * HOUR))
unset FAKE_GITHUB_FAIL FAKE_GITHUB_PULLS
if [ "$RC" -ne 0 ] && grep -q "could not read builder PRs" "$WORK/out" && grep -q "builder PRs posted 0" "$WORK/out"; then
    pass "GitHub unreachable: Linear still reconciled, then the run fails (pages)"
else
    fail "GitHub failure swallowed: rc=$RC $(cat "$WORK/out")"
fi

printf '\n── A merged fix that did not clear its finding is flagged once, after a grace period\n'

iso() { python3 -c 'import datetime,sys; print(datetime.datetime.fromtimestamp(int(sys.argv[1]), datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))' "$1"; }
MERGED=$((T0 + 5 * HOUR))
{
    printf '['
    pr 7 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): fix the threshold" "$(iso "$MERGED")"; printf ','
    pr 11 "$BR" ignaciojimenez-builder o/r "[hand-back] fleet#${REF#*-}: no fix passed the unit tests and the rig" "$(iso "$MERGED")"
    printf ']'
} > "$WORK/pulls.json"
export FAKE_GITHUB_PULLS="$WORK/pulls.json"
sweep $((MERGED + 5 * HOUR)) "$ALL" "$DISK"
run $((MERGED + 5 * HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops commentCreate)" = 0 ]; then pass "within the grace period: no comment"; else fail "early: $(cat "$WORK/out")"; fi
sweep $((MERGED + 6 * HOUR)) "$ALL"
run $((MERGED + 6 * HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops commentCreate)" = 0 ]; then pass "finding gone after the merge: no comment"; else fail "absent finding flagged: $(cat "$WORK/out")"; fi
sweep $((MERGED + 7 * HOUR)) "$ALL" "$DISK"
run $((MERGED + 7 * HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops commentCreate)" = 1 ] &&
   comments_of 0 | grep -q "fix did not clear this finding.*pull/7 was merged 7h ago"; then
    pass "merged fix, finding present after the grace period: one comment naming the PR"
else
    fail "persisting finding: rc=$RC $(cat "$WORK/out") / $(comments_of 0 | tail -2)"
fi
if ! comments_of 0 | grep "did not clear" | grep -q "pull/11"; then pass "a merged hand-back is not flagged"; else fail "hand-back flagged"; fi
sweep $((MERGED + 8 * HOUR)) "$ALL" "$DISK"
run $((MERGED + 8 * HOUR))
if [ "$(ops commentCreate)" = 0 ]; then pass "the same merged PR is flagged only once"; else fail "flagged twice"; fi
unset FAKE_GITHUB_PULLS

printf '\n── An open builder PR holds its issue open (PER-177)\n'

labels_of() { python3 -c 'import json,sys; print(",".join(sorted(json.load(open(sys.argv[1]))["issues"][int(sys.argv[2])]["labelIds"])))' "$FAKE_LINEAR_DB" "$1"; }
state_id_of() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][int(sys.argv[2])].get("stateId", ""))' "$FAKE_LINEAR_DB" "$1"; }
# fresh_fault — one open issue for the disk finding, marked absent at T0 + 1 h.
fresh_fault() {
    rm -f "$FAKE_LINEAR_DB"; rm -rf "$WORK/state" "$AGENT_DIR/incidents"; mkdir -p "$WORK/state" "$AGENT_DIR/incidents"
    echo '[]' > "$WORK/pulls.json"
    sweep "$T0" "$ALL" "$DISK"
    run "$T0"
    REF=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["identifier"])' "$FAKE_LINEAR_DB")
    BR="builder/fleet-${REF#*-}"
}
export FAKE_GITHUB_PULLS="$WORK/pulls.json"
GONE=$((T0 + HOUR))   # the sweep that first finds the fault absent

fresh_fault
printf '[%s]' "$(pr 41 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): raise the threshold")" > "$WORK/pulls.json"
sweep "$GONE" "$ALL"
run "$GONE"
sweep $((GONE + CLOSE)) "$ALL"
run $((GONE + CLOSE))
if [ "$RC" -eq 0 ] && [ "$(issue_state 0)" = started ] && [ "$(state_id_of 0)" = state-in-review ] &&
   comments_of 0 | grep -q "^Not closed: the finding has been absent for 24h, but the builder's PR https://github.com/o/r/pull/41 is still open." &&
   ! comments_of 0 | grep -q "Closed by agent-lxc"; then
    pass "absent past the window with an open fix PR: not closed, moved to In Review, saying why"
else
    fail "open PR: rc=$RC state=$(issue_state 0)/$(state_id_of 0) $(cat "$WORK/out") / $(comments_of 0)"
fi
if grep -q "held for a PR 1, closed 0" "$WORK/out"; then pass "the run counts it as held, not closed"; else fail "summary: $(tail -1 "$WORK/out")"; fi
sweep $((GONE + CLOSE + HOUR)) "$ALL"
run $((GONE + CLOSE + HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops commentCreate)" = 0 ] && ! grep -q state-in-review "$FAKE_LINEAR_LOG" &&
   [ "$(issue_state 0)" = started ]; then
    pass "still open on the next sweep: no second comment, no second state write"
else
    fail "held twice: $(cat "$FAKE_LINEAR_LOG")"
fi
if [ "$(labels_of 0)" = "label-broken,label-fleet,label-laptop" ]; then
    pass "a held issue stays on the morning list as needs/laptop"
else
    fail "held issue labels: $(labels_of 0)"
fi
printf '[%s]' "$(pr 41 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): raise the threshold" "$(iso $((GONE + CLOSE + 2 * HOUR)))")" > "$WORK/pulls.json"
sweep $((GONE + CLOSE + 2 * HOUR)) "$ALL"
run $((GONE + CLOSE + 2 * HOUR))
if [ "$RC" -eq 0 ] && [ "$(issue_state 0)" = completed ] && comments_of 0 | grep -q "Closed by agent-lxc fleet sweep — absent for 26h"; then
    pass "the PR merged: the next sweep closes the issue as before"
else
    fail "merged PR: state=$(issue_state 0) $(cat "$WORK/out")"
fi

fresh_fault
printf '[%s]' "$(pr 42 "$BR" ignaciojimenez-builder o/r "[hand-back] fleet#${REF#*-}: no fix passed the unit tests and the rig")" > "$WORK/pulls.json"
sweep "$GONE" "$ALL"
run "$GONE"
sweep $((GONE + CLOSE)) "$ALL"
run $((GONE + CLOSE))
if [ "$(issue_state 0)" = started ] && comments_of 0 | grep -q "PR https://github.com/o/r/pull/42 is still open"; then
    pass "an open hand-back holds the issue too: it waits for his decision"
else
    fail "hand-back: state=$(issue_state 0) $(cat "$WORK/out")"
fi
printf '[{"html_url":"https://github.com/o/r/pull/42","title":"[hand-back] fleet#%s: x","user":{"login":"ignaciojimenez-builder"},"head":{"ref":"%s","repo":{"full_name":"o/r"}},"merged_at":null,"state":"closed"}]' "${REF#*-}" "$BR" > "$WORK/pulls.json"
sweep $((GONE + CLOSE + HOUR)) "$ALL"
run $((GONE + CLOSE + HOUR))
if [ "$RC" -eq 0 ] && [ "$(issue_state 0)" = completed ]; then
    pass "the PR closed unmerged: the next sweep closes the issue"
else
    fail "closed PR: state=$(issue_state 0) $(cat "$WORK/out")"
fi

fresh_fault
printf '[%s]' "$(pr 43 "builder/fleet-1" ignaciojimenez-builder o/r "fix(fleet#1): another issue"),$(pr 44 "$BR" mallory mallory/r "fix(fleet#${REF#*-}): from a fork")" > "$WORK/pulls.json"
sweep "$GONE" "$ALL"
run "$GONE"
sweep $((GONE + CLOSE)) "$ALL"
run $((GONE + CLOSE))
if [ "$RC" -eq 0 ] && [ "$(issue_state 0)" = completed ]; then
    pass "another issue's PR, or a fork's, holds nothing: closed after the window"
else
    fail "held by a PR that is not its own: state=$(issue_state 0) $(cat "$WORK/out")"
fi

fresh_fault
sweep "$GONE" "$ALL"
run "$GONE"
FAKE_GITHUB_FAIL=1; export FAKE_GITHUB_FAIL
sweep $((GONE + CLOSE)) "$ALL"
run $((GONE + CLOSE))
unset FAKE_GITHUB_FAIL
if [ "$RC" -ne 0 ] && [ "$(issue_state 0)" = unstarted ] && [ "$(ops issueUpdate)" = 0 ] &&
   grep -q "the builder's PRs could not be read; not closing" "$WORK/out"; then
    pass "GitHub unreachable at the window: nothing closes, and the run fails (pages)"
else
    fail "closed blind: rc=$RC state=$(issue_state 0) $(cat "$WORK/out")"
fi
sweep $((GONE + CLOSE + HOUR)) "$ALL"
run $((GONE + CLOSE + HOUR))
if [ "$RC" -eq 0 ] && [ "$(issue_state 0)" = completed ]; then
    pass "GitHub back and no PR: the next sweep closes it"
else
    fail "did not catch up: rc=$RC state=$(issue_state 0) $(cat "$WORK/out")"
fi
unset FAKE_GITHUB_PULLS

printf '\n── A hand-back comment says why the builder handed back\n'

# The titles fleet_builder_run.sh writes: the poller's reason for a plan that
# failed the Build check, or its default after the attempts ran out.
export FAKE_GITHUB_PULLS="$WORK/pulls.json"
handback_line() {  # handback_line <title> — the filer's comment line for that hand-back
    fresh_fault
    printf '[%s]' "$(pr 51 "$BR" ignaciojimenez-builder o/r "[hand-back] fleet#${REF#*-}: $1")" > "$WORK/pulls.json"
    sweep "$GONE" "$ALL" "$DISK"
    run "$GONE"
    comments_of 0 | grep "^\*\*Builder handed this back\*\*"
}
line=$(handback_line "the Tier 2 plan did not pass the Build check")
case "$line" in
    *"the Tier 2 plan did not pass the Build check"*"https://github.com/o/r/pull/51")
        case "$line" in
            *"unit tests"*) fail "a Build-check hand-back still claims the tests ran: $line" ;;
            *) pass "a Build-check hand-back says the plan failed the Build check, not the tests" ;;
        esac ;;
    *) fail "Build-check hand-back: $line / $(cat "$WORK/out")" ;;
esac
line=$(handback_line "no change passed the unit tests and the rig")
case "$line" in
    *"no fix passed the unit tests and the rig"*"https://github.com/o/r/pull/51") pass "a tests-and-rig hand-back keeps its wording" ;;
    *) fail "tests-and-rig hand-back: $line / $(cat "$WORK/out")" ;;
esac
line=$(handback_line "a reason this filer has never seen")
case "$line" in
    *"Build check"*|*"unit tests"*|'') fail "an unknown hand-back reason was guessed: $line / $(cat "$WORK/out")" ;;
    *"https://github.com/o/r/pull/51") pass "an unknown reason: handed back, see the PR, nothing invented" ;;
    *) fail "unknown hand-back: $line" ;;
esac
unset FAKE_GITHUB_PULLS

printf '\n── Needs you: one needs/* label per issue, from facts\n'

why_of() { sed -n 2p "$WORK/state/needs/$1" 2>/dev/null; }
rm -f "$FAKE_LINEAR_DB"; rm -rf "$WORK/state" "$AGENT_DIR/incidents"; mkdir -p "$WORK/state" "$AGENT_DIR/incidents"
sweep "$T0" "$ALL" "$DISK"
run "$T0"
REF=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["identifier"])' "$FAKE_LINEAR_DB")
BR="builder/fleet-${REF#*-}"
echo '[]' > "$WORK/pulls.json"
export FAKE_GITHUB_PULLS="$WORK/pulls.json"

sweep $((T0 + HOUR)) "$ALL" "$DISK"
run $((T0 + HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops issueUpdate)" = 0 ] && [ "$(labels_of 0)" = "label-broken,label-fleet" ]; then
    pass "failing for 1 h with no plan and no PR: no label (the machine is on it)"
else
    fail "early label: rc=$RC $(cat "$FAKE_LINEAR_LOG") / $(cat "$WORK/out")"
fi

PLAN="$AGENT_DIR/plans/lamp.md"
printf '# Power-cycle the floor lamp plug\n\n- **Severity:** degraded\n- **Action:** host-action\n- **Build check:** n/a (Action: host-action)\n' > "$PLAN"
printf '%s %s %s\n' "$T0" $((T0 + HOUR)) "$PLAN" > "$AGENT_DIR/incidents/$KEY"
sweep $((T0 + 2 * HOUR)) "$ALL" "$DISK"
run $((T0 + 2 * HOUR))
if [ "$RC" -eq 0 ] && [ "$(labels_of 0)" = "label-broken,label-fleet,label-hands" ] &&
   why_of "$REF" | grep -q "^Power-cycle the floor lamp plug. The plan on this issue says what to do. Last seen"; then
    pass "a host-action plan: needs/hands, with the plan's title as the reason"
else
    fail "host-action: rc=$RC labels=$(labels_of 0) why=$(why_of "$REF") / $(cat "$WORK/out")"
fi
sweep $((T0 + 3 * HOUR)) "$ALL" "$DISK"
run $((T0 + 3 * HOUR))
if [ "$(ops issueUpdate)" = 0 ]; then pass "the same verdict next run: no write"; else fail "rewrote: $(cat "$FAKE_LINEAR_LOG")"; fi

sweep $((T0 + 4 * HOUR)) "$ALL"
run $((T0 + 4 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-fleet" ] && [ ! -e "$WORK/state/needs/$REF" ]; then
    pass "the fault cleared: needs/hands comes off, agent/fleet and kind stay"
else
    fail "cleared fault kept its label: $(labels_of 0) / $(cat "$WORK/out")"
fi

printf '%s %s -\n' "$T0" "$T0" > "$AGENT_DIR/incidents/$KEY"
sweep $((T0 + 23 * HOUR)) "$ALL" "$DISK"
run $((T0 + 23 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-fleet" ]; then pass "23 h with no plan: still no label"; else fail "early decision: $(labels_of 0)"; fi
sweep $((T0 + 25 * HOUR)) "$ALL" "$DISK"
run $((T0 + 25 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ] &&
   why_of "$REF" | grep -q "has failed for 25h and nothing has explained it"; then
    pass "25 h with no plan: needs/decision, saying nothing explained it"
else
    fail "unexplained fault: $(labels_of 0) $(why_of "$REF")"
fi

{
    printf '['
    pr 21 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): raise the threshold"
    printf ']'
} > "$WORK/pulls.json"
sweep $((T0 + 26 * HOUR)) "$ALL" "$DISK"
run $((T0 + 26 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-fleet,label-laptop" ] &&
   why_of "$REF" | grep -q "^Review and merge https://github.com/o/r/pull/21, then deploy it. It fixes \`$KEY\`, failing since .*: its alerts until then need nothing from you.$"; then
    pass "an open fix PR: needs/laptop, naming the PR and the alerts it fixes"
else
    fail "open PR: $(labels_of 0) $(why_of "$REF") / $(cat "$WORK/out")"
fi
if [ "$(ops issueUpdate)" = 1 ] && grep -q '"labelIds": \["label-fleet", "label-broken", "label-laptop"\]' "$FAKE_LINEAR_LOG"; then
    pass "one write, replacing the needs label and keeping every other label"
else
    fail "label write: $(grep issueUpdate "$FAKE_LINEAR_LOG")"
fi

{
    printf '['
    pr 22 "$BR" ignaciojimenez-builder o/r "[hand-back] fleet#${REF#*-}: no fix passed the unit tests and the rig"; printf ','
    pr 21 "$BR" ignaciojimenez-builder o/r "fix(fleet#${REF#*-}): raise the threshold"
    printf ']'
} > "$WORK/pulls.json"
sweep $((T0 + 27 * HOUR)) "$ALL" "$DISK"
run $((T0 + 27 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ] && why_of "$REF" | grep -q "The builder gave up: https://github.com/o/r/pull/22"; then
    pass "the newest PR is a hand-back: needs/decision"
else
    fail "hand-back: $(labels_of 0) $(why_of "$REF")"
fi

printf '[{"html_url":"https://github.com/o/r/pull/23","title":"fix(fleet#%s): x","user":{"login":"ignaciojimenez-builder"},"head":{"ref":"%s","repo":{"full_name":"o/r"}},"merged_at":null,"state":"closed"}]' "${REF#*-}" "$BR" > "$WORK/pulls.json"
sweep $((T0 + 28 * HOUR)) "$ALL" "$DISK"
run $((T0 + 28 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ] && why_of "$REF" | grep -q "pull/23 was closed without merging"; then
    pass "a fix closed unmerged while the fault persists: needs/decision"
else
    fail "closed PR: $(labels_of 0) $(why_of "$REF")"
fi

FAKE_GITHUB_FAIL=1; export FAKE_GITHUB_FAIL
echo '[]' > "$WORK/pulls.json"
sweep $((T0 + 29 * HOUR)) "$ALL"
run $((T0 + 29 * HOUR))
unset FAKE_GITHUB_FAIL
if [ "$RC" -ne 0 ] && [ "$(ops issueUpdate)" = 0 ] && [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ]; then
    pass "GitHub unreachable: no label moves (a missing PR list is not \"no PR\")"
else
    fail "moved labels blind: rc=$RC $(labels_of 0) $(cat "$FAKE_LINEAR_LOG")"
fi

FAKE_LINEAR_NO_LABELS=1; export FAKE_LINEAR_NO_LABELS
sweep $((T0 + 30 * HOUR)) "$ALL"
run $((T0 + 30 * HOUR))
unset FAKE_LINEAR_NO_LABELS
if [ "$(ops issueUpdate)" = 0 ] && grep -q "came back without its labels" "$WORK/out"; then
    pass "labels missing from the response: nothing written (the write would strip agent/fleet)"
else
    fail "wrote without labels: $(cat "$FAKE_LINEAR_LOG") / $(cat "$WORK/out")"
fi

# The builder's own tasks: his issues. Seeded straight into the fake.
python3 - "$FAKE_LINEAR_DB" <<'PY'
import json, sys
db = json.load(open(sys.argv[1]))
for n, labels in ((950, ["label-builder", "label-new"]), (951, ["label-builder", "label-decision"])):
    db["issues"].append({"id": f"iss-task-{n}", "identifier": f"PER-{n}", "title": f"task {n}",
        "teamId": "team-per", "labelIds": labels, "stateId": "state-todo",
        "state_type": "unstarted", "attachments": [], "comments": []})
json.dump(db, open(sys.argv[1], "w"))
PY
{
    printf '['
    pr 31 "builder/fleet-950" ignaciojimenez-builder o/r "feat(fleet#950): the task"
    printf ']'
} > "$WORK/pulls.json"
sweep $((T0 + 31 * HOUR)) "$ALL"
run $((T0 + 31 * HOUR))
if [ "$(labels_of 1)" = "label-builder,label-laptop,label-new" ] && why_of PER-950 | grep -q "^Review and merge https://github.com/o/r/pull/31, then deploy it.$"; then
    pass "a builder task with an open PR: needs/laptop added, its own labels kept"
else
    fail "task PR: $(labels_of 1) $(why_of PER-950) / $(cat "$WORK/out")"
fi
if [ "$(labels_of 2)" = "label-builder,label-decision" ]; then
    pass "a builder task with no PR keeps the needs label he set"
else
    fail "took his label away: $(labels_of 2)"
fi

printf '\n── The morning list\n'

export FAKE_SLACK_LOG="$WORK/slack.log"
: > "$FAKE_SLACK_LOG"
printf 'CLAUDE_CODE_OAUTH_TOKEN=x\nAGENT_SLACK_ALERT=T000/B000/HOOKSECRET\nAGENT_SLACK_LOGGING=T000/B111/other\n' > "$WORK/agent.env"
digest() {
    : > "$FAKE_LINEAR_LOG"
    FLEET_LINEAR_NOW=$1 PATH="$WORK/bin:$PATH" "$SH" "$WORK/sync.sh" --needs-digest > "$WORK/out" 2>&1
    RC=$?
}
# Issue 0 (the disk fault) carries needs/decision; one more open fleet issue
# needs nothing; PER-950 needs the laptop; PER-951 is his own (builder +
# decision) and is listed because the builder label marks it as built.
python3 - "$FAKE_LINEAR_DB" <<'PY'
import json, sys
db = json.load(open(sys.argv[1]))
db["issues"][0]["title"] = "cobra.disk-usage-threshold: :x: ALERT *Output:* ```=== disk usage 91%"
for i in db["issues"]:
    if i["identifier"] == "PER-950":
        i["title"] = "task 950 <x> & `y`"
db["issues"][0]["labelIds"] = ["label-fleet", "label-broken", "label-decision"]
db["issues"].append({"id": "iss-quiet", "identifier": "PER-960", "title": "quiet", "teamId": "team-per",
    "labelIds": ["label-fleet", "label-broken"], "state_type": "unstarted", "attachments": [], "comments": []})
db["issues"].append({"id": "iss-mine", "identifier": "PER-970", "title": "my backlog", "teamId": "team-per",
    "labelIds": ["label-laptop"], "state_type": "unstarted", "attachments": [], "comments": []})
json.dump(db, open(sys.argv[1], "w"))
PY
digest $((T0 + 32 * HOUR))
if [ "$RC" -eq 0 ] && grep -q "^slack POST webhook-in-config$" "$FAKE_LINEAR_LOG" &&
   head -1 "$FAKE_SLACK_LOG" | grep -q '^:bust_in_silhouette: \*Needs you (3).\*'; then
    pass "posts one message headed with the count"
else
    fail "digest: rc=$RC $(cat "$WORK/out") / $(cat "$FAKE_LINEAR_LOG")"
fi
if awk '/^\*At the laptop\*$/{a=NR} /^\*Your decision\*$/{d=NR} END{exit !(a && d && a < d)}' "$FAKE_SLACK_LOG" &&
   grep -q "PER-950> task 950 " "$FAKE_SLACK_LOG" &&
   grep -q "^      Review and merge https://github.com/o/r/pull/31, then deploy it.$" "$FAKE_SLACK_LOG"; then
    pass "grouped laptop first, each item with its reason"
else
    fail "layout: $(cat "$FAKE_SLACK_LOG")"
fi
# shellcheck disable=SC2016  # literal backticks, not an expansion
if grep -q '> `cobra.disk-usage-threshold`$' "$FAKE_SLACK_LOG" && ! grep -q "ALERT" "$FAKE_SLACK_LOG"; then
    pass "a fleet incident shows its key as code, not the raw alert"
else
    fail "fleet line: $(grep -n "" "$FAKE_SLACK_LOG")"
fi
# shellcheck disable=SC2016  # literal backticks, not an expansion
if grep -q 'PER-950> task 950 &lt;x&gt; &amp;  y $' "$FAKE_SLACK_LOG" && ! grep -q '`y`' "$FAKE_SLACK_LOG"; then
    pass "a task title is escaped for Slack and loses its backticks"
else
    fail "unescaped: $(grep 950 "$FAKE_SLACK_LOG")"
fi
if grep -q "^:wrench: 1 more open fleet incident(s) are being built or clearing on their own" "$FAKE_SLACK_LOG" &&
   ! grep -q "my backlog" "$FAKE_SLACK_LOG"; then
    pass "fleet issues in hand are counted, not listed; his own backlog is left out"
else
    fail "scope: $(cat "$FAKE_SLACK_LOG")"
fi
if ! grep -q HOOKSECRET "$FAKE_LINEAR_ARGV"; then
    pass "the webhook never reaches argv"
else
    fail "webhook in argv"
fi
if [ "$(ops issueUpdate)" = 0 ] && [ "$(ops commentCreate)" = 0 ] && [ "$(ops issueCreate)" = 0 ]; then
    pass "the morning list writes nothing to Linear"
else
    fail "digest wrote: $(cat "$FAKE_LINEAR_LOG")"
fi

python3 - "$FAKE_LINEAR_DB" <<'PY'
import json, sys
db = json.load(open(sys.argv[1]))
for i in db["issues"]:
    i["labelIds"] = [l for l in i["labelIds"] if l not in ("label-laptop", "label-hands", "label-decision")]
json.dump(db, open(sys.argv[1], "w"))
PY
: > "$FAKE_SLACK_LOG"
digest $((T0 + 33 * HOUR))
if [ "$RC" -eq 0 ] && [ ! -s "$FAKE_SLACK_LOG" ] && grep -q "nothing needs you" "$WORK/out"; then
    pass "nothing needs him: nothing is posted"
else
    fail "posted an empty list: $(cat "$FAKE_SLACK_LOG") / $(cat "$WORK/out")"
fi

FAKE_SLACK_REPLY=invalid_token; export FAKE_SLACK_REPLY
python3 - "$FAKE_LINEAR_DB" <<'PY'
import json, sys
db = json.load(open(sys.argv[1]))
db["issues"][0]["labelIds"].append("label-hands")
json.dump(db, open(sys.argv[1], "w"))
PY
digest $((T0 + 34 * HOUR))
unset FAKE_SLACK_REPLY
if [ "$RC" -ne 0 ] && grep -q "Slack refused the morning list: invalid_token" "$WORK/out"; then
    pass "Slack refusing the post fails the run (the wrapper pages)"
else
    fail "refusal swallowed: rc=$RC $(cat "$WORK/out")"
fi

printf 'AGENT_SLACK_LOGGING=T000/B111/other\n' > "$WORK/agent.env"
digest $((T0 + 35 * HOUR))
if [ "$RC" -ne 0 ] && grep -q "no usable AGENT_SLACK_ALERT" "$WORK/out"; then
    pass "no alert webhook: fails rather than skip the list"
else
    fail "missing webhook: rc=$RC $(cat "$WORK/out")"
fi
unset FAKE_GITHUB_PULLS FAKE_SLACK_LOG

printf '\n── A fault filed again after its issue closed (PER-216)\n'

# The incident file outlives the issue (investigate.sh keeps it 30 days), so a
# key that comes back still names the plan the closed issue already carries.
# P1 is a repo-change plan whose Build check passed long ago: on its own it
# would read as "the builder has opened no PR", the blame this must not lay.
P1="$AGENT_DIR/plans/p1.md"
P2="$AGENT_DIR/plans/p2.md"
printf '# Raise the disk threshold\n\n- **Severity:** degraded\n- **Action:** repo-change\n- **Build check:** passed\n\nCause: the first look.\n' > "$P1"
touch -t 202510010000 "$P1"
issue_ref() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][int(sys.argv[2])]["identifier"])' "$FAKE_LINEAR_DB" "$1"; }
comment_count() { python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["issues"][int(sys.argv[2])]["comments"]))' "$FAKE_LINEAR_DB" "$1"; }
created_at() {  # created_at <issue index> <epoch> — the fake has no clock
    python3 - "$FAKE_LINEAR_DB" "$1" "$(iso "$2")" <<'PY'
import json, sys
db = json.load(open(sys.argv[1]))
db["issues"][int(sys.argv[2])]["createdAt"] = sys.argv[3]
json.dump(db, open(sys.argv[1], "w"))
PY
}
export FAKE_GITHUB_PULLS="$WORK/pulls.json"
RETURN=$((T0 + 4 * HOUR + CLOSE))   # the sweep that finds the fault again

# filed_then_closed [merged|unrecorded] — issue 0 opens for the disk finding,
# gets P1 as a comment, and closes after a day absent. The incident file still
# names P1 afterwards. "merged": a builder fix for it merged 2 h in.
# "unrecorded": the issue was opened before the filer kept its key record.
filed_then_closed() {
    rm -f "$FAKE_LINEAR_DB"; rm -rf "$WORK/state" "$AGENT_DIR/incidents"; mkdir -p "$WORK/state" "$AGENT_DIR/incidents"
    echo '[]' > "$WORK/pulls.json"
    sweep "$T0" "$ALL" "$DISK"
    run "$T0"
    REF1=$(issue_ref 0)
    [ "${1:-}" != unrecorded ] || rm -rf "$WORK/state/keys"
    printf '%s %s %s\n' "$T0" "$T0" "$P1" > "$AGENT_DIR/incidents/$KEY"
    if [ "${1:-}" = merged ]; then
        printf '[%s]' "$(pr 61 "builder/fleet-${REF1#*-}" ignaciojimenez-builder o/r "fix(fleet#${REF1#*-}): raise the threshold" "$(iso $((T0 + 2 * HOUR)))")" > "$WORK/pulls.json"
    fi
    sweep $((T0 + HOUR)) "$ALL" "$DISK"
    run $((T0 + HOUR))
    sweep $((T0 + 3 * HOUR)) "$ALL"
    run $((T0 + 3 * HOUR))
    sweep $((T0 + 3 * HOUR + CLOSE)) "$ALL"
    run $((T0 + 3 * HOUR + CLOSE))
    if [ "$(issue_state 0)" != completed ] || ! comments_of 0 | grep -q "the first look"; then
        fail "setup: $REF1 should carry P1 and be closed: state=$(issue_state 0) $(cat "$WORK/out")"
    fi
}

filed_then_closed
sweep "$RETURN" "$ALL" "$DISK"
run "$RETURN"
REF2=$(issue_ref 1)
if [ "$RC" -eq 0 ] && [ "$(issues_total)" = 2 ] && ! comments_of 1 | grep -q -e "Tier 2 investigation plan" -e "the first look"; then
    pass "the incident file still names P1: the new issue does not get P1 as news"
else
    fail "stale plan posted to $REF2: rc=$RC $(comments_of 1) / $(cat "$WORK/out")"
fi
if [ "$(comment_count 1)" = 1 ] && comments_of 1 | grep -q "^\*\*Filed before as $REF1\*\*"; then
    pass "one comment on the new issue, naming the closed one"
else
    fail "link to $REF1: $(comment_count 1) comment(s): $(comments_of 1)"
fi
sweep $((RETURN + HOUR)) "$ALL" "$DISK"
run $((RETURN + HOUR))
if [ "$RC" -eq 0 ] && [ "$(ops commentCreate)" = 0 ]; then
    pass "the next sweep posts neither P1 nor a second link"
else
    fail "next sweep wrote: $(cat "$FAKE_LINEAR_LOG")"
fi
printf '# Second look\n\nCause: P2, the fresh look.\n' > "$P2"
printf '%s %s %s\n' "$RETURN" "$RETURN" "$P2" > "$AGENT_DIR/incidents/$KEY"
sweep $((RETURN + 2 * HOUR)) "$ALL" "$DISK"
run $((RETURN + 2 * HOUR))
if [ "$(ops commentCreate)" = 1 ] && comments_of 1 | grep -q "P2, the fresh look"; then
    pass "Tier 2 re-explains it on the new issue: P2 is posted"
else
    fail "P2 not posted: $(cat "$FAKE_LINEAR_LOG") / $(cat "$WORK/out")"
fi

filed_then_closed
printf '# Second look\n\nCause: P2, the fresh look.\n' > "$P2"
printf '%s %s %s\n' "$T0" $((RETURN - HOUR)) "$P2" > "$AGENT_DIR/incidents/$KEY"
sweep "$RETURN" "$ALL" "$DISK"
run "$RETURN"
if [ "$RC" -eq 0 ] && comments_of 1 | grep -q "P2, the fresh look" && ! comments_of 1 | grep -q "the first look"; then
    pass "Tier 2 wrote P2 after the close: the new issue gets P2"
else
    fail "P2 written after the close: rc=$RC $(comments_of 1) / $(cat "$WORK/out")"
fi

filed_then_closed merged
sweep "$RETURN" "$ALL" "$DISK"
run "$RETURN"
created_at 1 "$RETURN"
sweep $((RETURN + HOUR)) "$ALL" "$DISK"
run $((RETURN + HOUR))
REF2=$(issue_ref 1)
if [ "$RC" -eq 0 ] && [ "$(labels_of 1)" = "label-broken,label-decision,label-fleet" ] &&
   why_of "$REF2" | grep -q "https://github.com/o/r/pull/61 was merged .*h ago" &&
   why_of "$REF2" | grep -q "did not hold" && ! why_of "$REF2" | grep -q "opened no PR"; then
    pass "the closed issue's builder fix merged: the new issue names it as merged and not holding"
else
    fail "merged fix on $REF1: rc=$RC labels=$(labels_of 1) why=$(why_of "$REF2") / $(cat "$WORK/out")"
fi

filed_then_closed unrecorded
sweep "$RETURN" "$ALL" "$DISK"
run "$RETURN"
created_at 1 "$RETURN"
sweep $((RETURN + HOUR)) "$ALL" "$DISK"
run $((RETURN + HOUR))
REF2=$(issue_ref 1)
if [ "$RC" -eq 0 ] && [ "$(labels_of 1)" = "label-broken,label-fleet" ] && ! why_of "$REF2" | grep -q "opened no PR"; then
    pass "no PR anywhere and only the old plan: the builder is not blamed for not building it"
else
    fail "inherited plan: labels=$(labels_of 1) why=$(why_of "$REF2") / $(cat "$WORK/out")"
fi
if comments_of 1 | grep -q "^\*\*Filed before as $REF1\*\*"; then
    pass "an issue opened before the key record existed is still linked"
else
    fail "unrecorded $REF1 not linked: $(comments_of 1)"
fi
sweep $((RETURN + 25 * HOUR)) "$ALL" "$DISK"
run $((RETURN + 25 * HOUR))
if [ "$(labels_of 1)" = "label-broken,label-decision,label-fleet" ] &&
   why_of "$REF2" | grep -q "came back 25h ago.*no new Tier 2 plan"; then
    pass "a day on with no fresh plan: needs/decision, saying nothing re-explained it"
else
    fail "unexplained recurrence: labels=$(labels_of 1) why=$(why_of "$REF2") / $(cat "$WORK/out")"
fi
unset FAKE_GITHUB_PULLS

printf '\n── The credential never reaches argv\n'

if grep -q "$TOKEN" "$FAKE_LINEAR_ARGV"; then
    fail "token appeared in curl's argv"
elif grep -q -- "-H @$WORK/auth.header" "$FAKE_LINEAR_ARGV"; then
    pass "curl got the header as a file ($(wc -l < "$FAKE_LINEAR_ARGV" | tr -d ' ') calls, token in none)"
else
    fail "could not find the header-file argument: $(head -1 "$FAKE_LINEAR_ARGV")"
fi

printf '\n── Keys match investigate.sh character for character\n'

extract() { sed -n '/^incident_key() {/,/^}/p' "$1"; }
if [ -n "$(extract "$TEMPLATE")" ] &&
   [ "$(extract "$TEMPLATE")" = "$(extract "$REPO_ROOT/scripts/services/agent/investigate.sh.j2")" ]; then
    pass "incident_key() is identical in both scripts"
else
    fail "incident_key() differs between fleet_linear_sync.sh and investigate.sh"
fi

printf '\n── An alert fault whose fix merged clears on silence, not on the quiet window\n'

# PER-220, 2026-12-11: the check's last alert was 22 h before the merge check,
# inside the 26 h quiet window, so the key still read as current. The fix was
# deployed and passing; the filer said it "did not clear" and set
# needs/decision. A key only an alert names fails after a merge only if an
# alert names it after the merge.
rm -f "$FAKE_LINEAR_DB"; rm -rf "$WORK/state" "$AGENT_DIR/incidents" "$AGENT_DIR/handoff"
mkdir -p "$WORK/state" "$AGENT_DIR/incidents" "$AGENT_DIR/handoff"
AKEY=cobra.plex
A0=$((T0 + 100 * HOUR))
printf 'cobra: ALERT: Script Failed on cobra: Plex Media Server is not running\n' > "$AGENT_DIR/handoff/$AKEY"
printf '%s %s -\n' "$A0" "$A0" > "$AGENT_DIR/incidents/$AKEY"
echo '[]' > "$WORK/pulls.json"
export FAKE_GITHUB_PULLS="$WORK/pulls.json"
sweep "$A0" "$ALL"
run "$A0"
AREF=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["issues"][0]["identifier"])' "$FAKE_LINEAR_DB" 2>/dev/null)
if [ "$RC" -eq 0 ] && [ "$(issues_total)" = 1 ] && grep -q "from alerts" "$WORK/out"; then
    pass "an alert-only fault opens its issue"
else
    fail "alert issue: rc=$RC $(cat "$WORK/out")"
fi
AMERGED=$((A0 + 2 * HOUR))
{
    printf '['
    pr 31 "builder/fleet-${AREF#*-}" ignaciojimenez-builder o/r "fix(fleet#${AREF#*-}): use the plexmediaserver unit" "$(iso "$AMERGED")"
    printf ']'
} > "$WORK/pulls.json"
sweep $((AMERGED + 7 * HOUR)) "$ALL"
run $((AMERGED + 7 * HOUR))
if [ "$RC" -eq 0 ] && ! comments_of 0 | grep -q "did not clear" &&
   [ "$(labels_of 0)" = "label-broken,label-fleet" ]; then
    pass "merged 7 h ago, last alert before the merge: no 'did not clear', no needs/decision"
else
    fail "flagged a fix on an alert from before its merge: labels=$(labels_of 0) $(comments_of 0 | tail -1) / $(cat "$WORK/out")"
fi
printf '%s %s -\n' "$A0" $((AMERGED + 8 * HOUR)) > "$AGENT_DIR/incidents/$AKEY"
sweep $((AMERGED + 9 * HOUR)) "$ALL"
run $((AMERGED + 9 * HOUR))
if [ "$RC" -eq 0 ] && comments_of 0 | grep -q "fix did not clear this finding.*pull/31 was merged 9h ago" &&
   [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ]; then
    pass "an alert after the merge: 'did not clear' once, and needs/decision"
else
    fail "missed an alert after the merge: labels=$(labels_of 0) / $(cat "$WORK/out")"
fi
unset FAKE_GITHUB_PULLS

printf '\n── A new fault after a builder merge names the suspect (ROLLBACK.md § 1)\n'

# A fix that breaks something else files as an unrelated fault. The filer names
# every builder PR merged in the last 24 h, before the fault first appeared,
# whose "Deploy, then check" block reaches the fault's host. Each case below
# that must stay silent differs by one fact from the case that must act.
S0=$((T0 + 200 * HOUR))
SUSPECT_HEAD='^\*\*Suspect: a builder merge\.\*\* '
# bpr <number> <branch> <title> <merged epoch> <deploy commands, one per line,
# or empty> [key the block says it fixes] — a merged builder PR whose body has
# the sections fleet_builder_run.sh writes.
bpr() {
    _cmds=$5
    # shellcheck disable=SC2016  # literal backticks, not an expansion
    _body=$(
        printf 'The model summary.\n\n## Verification\n\n- Unit tests: `ok`\n\n## Deploy, then check\n\n'
        if [ -n "$_cmds" ]; then
            printf 'From the laptop, after merging:\n\n```sh\n%s\n```\n\nRun each command twice: the second run must report `changed=0` for every host.\n' "$_cmds"
        else
            printf 'Nothing to deploy: the change touches only tests and docs.\n'
        fi
        [ -z "${6:-}" ] || printf '\nThe fix holds when `%s` stops appearing: no alert or sweep names it.\n' "$6"
        printf '\n---\nbuilder-cost-usd: 1.00\nbuilder-attempt: 1\n'
    )
    jq -nc --arg n "$1" --arg br "$2" --arg t "$3" --arg m "$(iso "$4")" --arg b "$_body" \
        '{html_url: ("https://github.com/o/r/pull/" + $n), title: $t, state: "closed",
          user: {login: "ignaciojimenez-builder"}, head: {ref: $br, repo: {full_name: "o/r"}},
          merged_at: $m, body: $b}'
}
# pulls <pr json> ... — the list GitHub returns.
pulls() { printf '%s\n' "$@" | jq -s . > "$WORK/pulls.json"; }
suspect_fresh() {
    rm -f "$FAKE_LINEAR_DB"; rm -rf "$WORK/state" "$AGENT_DIR/incidents" "$AGENT_DIR/handoff"
    mkdir -p "$WORK/state" "$AGENT_DIR/incidents" "$AGENT_DIR/handoff"
    echo '[]' > "$WORK/pulls.json"
}
# suspect_comments <issue index> — the filer's suspect comments on it.
suspect_comments() { comments_of "$1" | grep -E '^\*\*Suspects?: '; }
PLEX="ansible-playbook ansible/playbooks/services.yml --limit cobra --tags plex"
HA="ansible-playbook ansible/playbooks/services.yml --limit dockassist --tags homeassistant"
MON="ansible-playbook ansible/playbooks/deploy_monitoring.yml"
export FAKE_GITHUB_PULLS="$WORK/pulls.json"

# A suspect named: merged 3 h before a new cobra finding, deploying to cobra.
suspect_fresh
pulls "$(bpr 70 builder/fleet-500 "fix(fleet#500): plex unit name" $((S0 - 3 * HOUR)) "$PLEX")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
SREF=$(issue_ref 0)
# shellcheck disable=SC2016  # literal backticks, not an expansion
if [ "$RC" -eq 0 ] && [ "$(suspect_comments 0 | wc -l | tr -d ' ')" = 1 ] &&
   comments_of 0 | grep -qx "${SUSPECT_HEAD}Appeared 3h after PR #70 merged, and that PR deploys to cobra. To roll back: \`bin/rollback builder/fleet-500\`" &&
   comments_of 0 | grep -q "^Merged is not deployed: nothing records what is deployed where" &&
   grep -q "suspects named 1" "$WORK/out"; then
    pass "a new fault 3 h after a merge that deploys to its host: one comment naming the PR and its rollback"
else
    fail "suspect not named: rc=$RC $(comments_of 0) / $(cat "$WORK/out")"
fi
created_at 0 "$S0"
sweep $((S0 + HOUR)) "$ALL" "$DISK"
run $((S0 + HOUR))
# shellcheck disable=SC2016  # literal backticks, not an expansion
if [ "$RC" -eq 0 ] && [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ] &&
   [ "$(why_of "$SREF")" = "\`$KEY\` appeared 3h after https://github.com/o/r/pull/70 merged, and that PR deploys to cobra. Roll it back with \`bin/rollback builder/fleet-500\`, or rule it out: merged is not deployed." ]; then
    pass "the next run sets needs/decision, saying roll it back or rule it out"
else
    fail "suspect label: labels=$(labels_of 0) why=$(why_of "$SREF") / $(cat "$WORK/out")"
fi
# The comment once only: two more runs, nothing more written.
sweep $((S0 + 2 * HOUR)) "$ALL" "$DISK"
run $((S0 + 2 * HOUR))
_w1=$(ops commentCreate)
sweep $((S0 + 3 * HOUR)) "$ALL" "$DISK"
run $((S0 + 3 * HOUR))
if [ "$RC" -eq 0 ] && [ "$_w1" = 0 ] && [ "$(ops commentCreate)" = 0 ] &&
   [ "$(suspect_comments 0 | wc -l | tr -d ' ')" = 1 ]; then
    pass "the suspect is named once: later runs comment nothing"
else
    fail "suspect comment repeated: $(suspect_comments 0) / $(cat "$FAKE_LINEAR_LOG")"
fi
# The fault clears: the label comes off with it.
sweep $((S0 + 4 * HOUR)) "$ALL"
run $((S0 + 4 * HOUR))
if [ "$(labels_of 0)" = "label-broken,label-fleet" ]; then
    pass "the fault clears: needs/decision comes off"
else
    fail "suspect label outlived the fault: $(labels_of 0)"
fi

# Silent: the block names another host; names no host; or a heading the model
# wrote in its summary names cobra while the harness's own block does not.
suspect_fresh
_fake_body=$(bpr 73 builder/fleet-503 "fix(fleet#503): x" $((S0 - 2 * HOUR)) "$HA" |
    jq -c --arg plex "$PLEX" '.body = "## Deploy, then check\n\n```sh\n" + $plex + "\n```\n\n" + .body')
pulls "$(bpr 71 builder/fleet-501 "fix(fleet#501): ha" $((S0 - 2 * HOUR)) "$HA")" \
      "$(bpr 72 builder/fleet-502 "fix(fleet#502): docs" $((S0 - 2 * HOUR)) "")" \
      "$_fake_body"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
created_at 0 "$S0"
sweep $((S0 + HOUR)) "$ALL" "$DISK"
run $((S0 + HOUR))
if [ "$RC" -eq 0 ] && [ -z "$(suspect_comments 0)" ] && [ "$(labels_of 0)" = "label-broken,label-fleet" ]; then
    pass "a block naming another host, naming no host, or a model-written heading: no suspect"
else
    fail "misattributed: $(suspect_comments 0) labels=$(labels_of 0) / $(cat "$WORK/out")"
fi

# deploy_monitoring.yml reaches every host; with --tags opnsense, only opnsense.
suspect_fresh
pulls "$(bpr 74 builder/fleet-504 "fix(fleet#504): wrapper" $((S0 - 4 * HOUR)) "$MON")" \
      "$(bpr 75 builder/fleet-505 "fix(fleet#505): opnsense" $((S0 - HOUR)) "$MON --tags opnsense")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
# shellcheck disable=SC2016  # literal backticks, not an expansion
if [ "$RC" -eq 0 ] && [ "$(suspect_comments 0 | wc -l | tr -d ' ')" = 1 ] &&
   comments_of 0 | grep -qx "${SUSPECT_HEAD}Appeared 4h after PR #74 merged, and that PR deploys to cobra. To roll back: \`bin/rollback builder/fleet-504\`"; then
    pass "deploy_monitoring.yml matches any host; its --tags opnsense run does not reach cobra"
else
    fail "deploy_monitoring: $(comments_of 0) / $(cat "$WORK/out")"
fi

# Older than the window: merged 25 h before.
suspect_fresh
pulls "$(bpr 76 builder/fleet-506 "fix(fleet#506): old" $((S0 - 25 * HOUR)) "$PLEX")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
if [ "$RC" -eq 0 ] && [ -z "$(suspect_comments 0)" ]; then
    pass "merged 25 h ago: not a suspect"
else
    fail "outside the window: $(suspect_comments 0)"
fi

# A fault seen before the merge. A sweep finding whose issue predates the
# merge; an alert whose open incident predates it. Then the control: the
# incident opened after the merge, so it is named, timed from the incident.
suspect_fresh
sweep $((S0 - 5 * HOUR)) "$ALL" "$DISK"
run $((S0 - 5 * HOUR))
created_at 0 $((S0 - 5 * HOUR))
pulls "$(bpr 77 builder/fleet-507 "fix(fleet#507): plex" $((S0 - 3 * HOUR)) "$PLEX")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
if [ "$RC" -eq 0 ] && [ -z "$(suspect_comments 0)" ] && grep -q "suspects named 0" "$WORK/out"; then
    pass "a finding already filed before the merge: not attributed to it"
else
    fail "pre-merge finding attributed: $(suspect_comments 0) / $(cat "$WORK/out")"
fi
AKEY=cobra.plex
alert_suspect() {  # alert_suspect <incident opened epoch>
    suspect_fresh
    printf 'cobra: ALERT: Script Failed on cobra: Plex Media Server is not running\n' > "$AGENT_DIR/handoff/$AKEY"
    printf '%s %s -\n' "$1" "$S0" > "$AGENT_DIR/incidents/$AKEY"
    pulls "$(bpr 78 builder/fleet-508 "fix(fleet#508): transmission" $((S0 - 3 * HOUR)) "$PLEX")"
    sweep "$S0" "$ALL"
    run "$S0"
}
alert_suspect $((S0 - 5 * HOUR))
if [ "$RC" -eq 0 ] && [ "$(issues_total)" = 1 ] && [ -z "$(suspect_comments 0)" ]; then
    pass "an alert whose incident opened before the merge: not attributed"
else
    fail "pre-merge alert attributed: $(suspect_comments 0) / $(cat "$WORK/out")"
fi
alert_suspect $((S0 - 2 * HOUR))
# shellcheck disable=SC2016  # literal backticks, not an expansion
if [ "$RC" -eq 0 ] && comments_of 0 | grep -qx "${SUSPECT_HEAD}Appeared 1h after PR #78 merged, and that PR deploys to cobra. To roll back: \`bin/rollback builder/fleet-508\`"; then
    pass "an alert whose incident opened 1 h after the merge: named, timed from the incident"
else
    fail "post-merge alert: $(comments_of 0) / $(cat "$WORK/out")"
fi

# A hand-back changes nothing.
suspect_fresh
pulls "$(bpr 79 builder/fleet-509 "[hand-back] fleet#509: no fix passed the unit tests and the rig" $((S0 - 2 * HOUR)) "$PLEX")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
if [ "$RC" -eq 0 ] && [ -z "$(suspect_comments 0)" ]; then
    pass "a merged hand-back: not a suspect"
else
    fail "hand-back attributed: $(suspect_comments 0)"
fi

# The fix for this very key is not its suspect: by branch (an issue the key
# had before, PER-216) or by the key its block says it fixes. Its not holding
# is a different fact, reported above.
suspect_fresh
mkdir -p "$WORK/state/keys"
printf 'PER-800\n' > "$WORK/state/keys/$KEY"
pulls "$(bpr 80 builder/fleet-800 "fix(fleet#800): threshold" $((S0 - 2 * HOUR)) "$PLEX")" \
      "$(bpr 83 builder/per-12 "feat(PER-12): threshold" $((S0 - 2 * HOUR)) "$PLEX" "$KEY")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
if [ "$RC" -eq 0 ] && comments_of 0 | grep -q "^\*\*Filed before as PER-800\*\*" && [ -z "$(suspect_comments 0)" ]; then
    pass "the key's own fix, by branch or by the key it names: not a suspect"
else
    fail "own fix attributed: $(comments_of 0) / $(cat "$WORK/out")"
fi

# Two suspects: both named, newest first, each with its rollback line.
suspect_fresh
pulls "$(bpr 81 builder/fleet-511 "fix(fleet#511): media" $((S0 - 5 * HOUR)) "ansible-playbook ansible/playbooks/services.yml --limit hifipi,cobra --tags plex")" \
      "$(bpr 82 builder/per-13 "feat(PER-13): wrapper" $((S0 - 2 * HOUR)) "$MON")"
sweep "$S0" "$ALL" "$DISK"
run "$S0"
SREF=$(issue_ref 0)
# shellcheck disable=SC2016  # literal backticks, not an expansion
_two=$(printf '%s\n' "**Suspects: 2 builder merges, newest first.** Each merged before this fault first appeared, and each deploys to cobra:" "" \
    "- Appeared 2h after PR #82 merged, and that PR deploys to cobra. To roll back: \`bin/rollback builder/per-13\`" \
    "- Appeared 5h after PR #81 merged, and that PR deploys to cobra. To roll back: \`bin/rollback builder/fleet-511\`")
if [ "$RC" -eq 0 ] && [ "$(comment_count 0)" = 1 ] &&
   [ "$(comments_of 0 | sed -n 1,4p)" = "$_two" ]; then
    pass "two suspects: one comment naming both, newest first"
else
    fail "two suspects: $(comments_of 0) / $(cat "$WORK/out")"
fi
created_at 0 "$S0"
sweep $((S0 + HOUR)) "$ALL" "$DISK"
run $((S0 + HOUR))
if [ "$(labels_of 0)" = "label-broken,label-decision,label-fleet" ] &&
   why_of "$SREF" | grep -q "appeared after 2 builder merges that deploy to cobra, newest https://github.com/o/r/pull/82\. "; then
    pass "two suspects: needs/decision, naming the newest and pointing at the comment"
else
    fail "two suspects label: $(labels_of 0) $(why_of "$SREF")"
fi
unset FAKE_GITHUB_PULLS

printf '\n'
if [ "$failures" -eq 0 ]; then
    printf '✅ fleet_linear_sync: all checks passed\n'
    exit 0
fi
printf '❌ fleet_linear_sync: %s check(s) failed\n' "$failures"
exit 1
