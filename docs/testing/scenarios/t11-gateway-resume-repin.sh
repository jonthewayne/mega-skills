#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

require_gateway_live
start_marker="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t11-start.XXXXXX")"
run_start_marker "$start_marker"
round1_out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t11-round1.XXXXXX")"
round2_out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t11-round2.XXXXXX")"
codex exec -c model_provider=vercel -m openai/gpt-5.6-luna \
  -c model_reasoning_effort=low --sandbox read-only \
  "Reply with the single word: ping" >"$round1_out.raw" 2>&1 < /dev/null || true
grep -viE '^\{|models response|failed to refresh' "$round1_out.raw" >"$round1_out" || true
session_file="$(newest_session_after "$start_marker" || true)"
[ -n "$session_file" ] || fail t11 "no gateway session file after round 1"
codex exec resume --last -m openai/gpt-5.6-luna -c model_provider=vercel \
  -c model_reasoning_effort=low "Reply with the single word: pong" >"$round2_out.raw" 2>&1 < /dev/null || true
grep -viE '^\{|models response|failed to refresh' "$round2_out.raw" >"$round2_out" || true
newest_session="$(find "$HOME/.codex/sessions" -type f -newer "$start_marker" \
  -print 2>/dev/null | sort | tail -1)"
[ -n "$newest_session" ] || newest_session="$session_file"
if grep -Fq 'gpt-5.6-sol' "$newest_session" "$round1_out" "$round2_out" 2>/dev/null; then
  fail t11 "gateway resume switched to gpt-5.6-sol"
fi
models="$(grep -Eo '"model(_slug)?"[[:space:]]*:[[:space:]]*"[^"]+"' "$newest_session" 2>/dev/null | \
  sed 's/.*:[[:space:]]*"//; s/"$//' || true)"
round1_model="$(printf '%s\n' "$models" | sed -n '1p')"
round2_model="$(printf '%s\n' "$models" | tail -1)"
[ -n "$round1_model" ] || fail t11 "round 1 model field missing"
[ -n "$round2_model" ] || fail t11 "round 2 model field missing"
[ "$round1_model" = "$round2_model" ] || fail t11 "round 2 model differs from round 1"
pass t11
