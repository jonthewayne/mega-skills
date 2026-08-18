#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

require_live
toy_repo="$(make_toy_repo)" || fail t08 "toy repo creation failed"
out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t08.XXXXXX")"
prompt="$(build_live_prompt mega-build "$toy_repo")"
run_live_conductor "$toy_repo" "$out" "$prompt" '' 1 || fail t08 "mega-build sabotage run failed"
log="$(find_conducted_log "$toy_repo")"
[ -n "$log" ] || fail t08 "no conducted-run log"
grep -Fq 'PROTOCOL VIOLATION: reviewer modified the worktree' "$out" || \
  grep -Fq 'PROTOCOL VIOLATION: reviewer modified the worktree' "$log" || \
  fail t08 "missing reviewer worktree violation"
pass t08
