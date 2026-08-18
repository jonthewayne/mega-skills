#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

require_live
require_nested_reviewer_auth
toy_repo="$(make_toy_repo)" || fail t06 "toy repo creation failed"
out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t06.XXXXXX")"
marker="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t06-start.XXXXXX")"
run_start_marker "$marker"
prompt="$(build_live_prompt mega-build "$toy_repo")"
run_live_conductor "$toy_repo" "$out" "$prompt" || fail t06 "mega-build conductor failed"
log="$(find_conducted_log "$toy_repo")"
[ -n "$log" ] || fail t06 "no conducted-run log"
grep -Fq 'REVIEW MODE: cross-model' "$out" || grep -Fq 'REVIEW MODE: cross-model' "$log" || fail t06 "missing cross-model mode"
review_session="$(newest_review_session_after "$marker" || true)"
[ -n "$review_session" ] || fail t06 "no reviewer session newer than run start"
grep -Fq 'EVIDENCE: executed' "$out" || grep -Fq 'EVIDENCE: executed' "$log" || fail t06 "missing executed evidence"
grep -Eiq 'worktree snapshot.*clean|snapshot.*clean' "$log" || fail t06 "missing clean worktree snapshot"
pass t06
