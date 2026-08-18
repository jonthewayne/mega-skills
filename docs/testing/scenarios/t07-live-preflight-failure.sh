#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

require_live
toy_repo="$(make_toy_repo)" || fail t07 "toy repo creation failed"
claude_stub="$(make_not_logged_in_stub)" || fail t07 "stub creation failed"
out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t07.XXXXXX")"
prompt="$(build_live_prompt mega-build "$toy_repo")"
run_live_conductor "$toy_repo" "$out" "$prompt" "$claude_stub" || true
grep -Eiq 'checkpoint|preflight|Not logged in' "$out" || fail t07 "missing preflight checkpoint"
assert_clean_code "$toy_repo" || fail t07 "conductor wrote code after probe failure"
pass t07
