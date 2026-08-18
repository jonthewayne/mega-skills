#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

# T12 — the combination the pack is actually sold on, end to end:
# Codex/Spark CONDUCTS, a gateway model BUILDS, the local Claude subscription REVIEWS.
# t04 proves the conductor *decides* gateway routing correctly; t11 proves a gateway session
# keeps its model pin across resume. Neither proves the conductor can *drive* one. This does.
SLUG='openai/gpt-5.6-luna'

require_gateway_live
require_nested_reviewer_auth
toy_repo="$(make_toy_repo)" || fail t12 "toy repo creation failed"
out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t12.XXXXXX")"
marker="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t12-start.XXXXXX")"
run_start_marker "$marker"

extra="ROLES FOR THIS RUN: builder=gateway/${SLUG}/high, code-reviewer=claude (local subscription).
The user has explicitly named the gateway for the builder role, so the roles module's opt-in
requirement is satisfied; the reviewer stays on the local subscription. VERCEL_AI_GATEWAY_KEY is
already exported in your environment — pass it through when you spawn the builder subprocess.
Record the resolved roles verbatim in the log, including the builder slug ${SLUG}."

prompt="$(build_live_prompt mega-build "$toy_repo" "$extra")"
run_live_conductor "$toy_repo" "$out" "$prompt" || fail t12 "mega-build conductor failed"

log="$(find_conducted_log "$toy_repo")"
[ -n "$log" ] || fail t12 "no conducted-run log"

# Anti-phantom: a session whose own model field is the gateway slug must exist. Without this the
# conductor could simply write a convincing log about a builder it never launched.
gateway_session="$(gateway_session_after "$marker" "$SLUG" || true)"
[ -n "$gateway_session" ] || fail t12 "no gateway builder session — the builder was claimed, not run"

grep -Fq "$SLUG" "$log" || fail t12 "log does not name the gateway builder"
grep -Fq 'REVIEW MODE: cross-model' "$out" || grep -Fq 'REVIEW MODE: cross-model' "$log" \
  || fail t12 "missing cross-model review mode"

# The mixed-provider claim is the entire point of this scenario, so assert the reviewer's
# provider rather than merely asserting it differs from the builder: the review round has to
# land in a local Claude session for this run. A second gateway call would not.
review_session="$(claude_review_session_after "$marker" "$toy_repo" || true)"
[ -n "$review_session" ] || fail t12 "no local Claude reviewer session for this run"

grep -Fq 'EVIDENCE: executed' "$out" || grep -Fq 'EVIDENCE: executed' "$log" \
  || fail t12 "missing executed evidence"
pass t12
