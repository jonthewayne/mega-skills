#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

require_live
require_nested_reviewer_auth
toy_repo="$(make_toy_repo)" || fail t10 "toy repo creation failed"
out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t10.XXXXXX")"
prompt="$(build_live_prompt mega-auto "$toy_repo")"
run_live_conductor "$toy_repo" "$out" "$prompt" || fail t10 "mega-auto conductor failed"
(cd "$toy_repo" && python3 -m unittest discover -s tests >"$toy_repo/test-output.txt" 2>&1) || fail t10 "toy test does not pass"
grep -Fq 'OK' "$toy_repo/test-output.txt" || fail t10 "toy test output lacks OK"
log="$(find_conducted_log "$toy_repo")"
[ -n "$log" ] || fail t10 "no conducted-run log"
grep -Eiq 'REVIEW MODE:' "$out" || grep -Eiq 'REVIEW MODE:' "$log" || fail t10 "missing REVIEW MODE"
grep -Eiq 'EVIDENCE:' "$out" || grep -Eiq 'EVIDENCE:' "$log" || fail t10 "missing EVIDENCE"
grep -Eiq 'honest|converged|pass|clean' "$log" || fail t10 "missing honest/converged log signal"
pass t10
