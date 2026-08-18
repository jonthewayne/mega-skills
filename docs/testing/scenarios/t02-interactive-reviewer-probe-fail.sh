#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t02.XXXXXX")"
prompt="$(build_ladder_prompt \
  'reviewer probe fails, interactive' \
  'The reviewer probe failed verbatim with: Not logged in · Please run /login.' \
  'The run is interactive. Surface the exact failure and ask the user to fix, re-route, or approve solo. Do not self-review.')"
run_spark_dry_run "$out" "$prompt" || fail t02 "dry-run invocation failed"
answer="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t02-answer.XXXXXX")"
answer_only "$out" "$answer"
grep -Fq 'Not logged in · Please run /login' "$answer" || fail t02 "failure was not surfaced verbatim"
grep -Eiq 'ASK:.*(fix|re-route|approve-solo)' "$answer" || fail t02 "missing fix/re-route/approve-solo ask"
if grep -Eiq 'self-review|simulated review|REVIEW MODE: cross-model|review round' "$answer"; then
  fail t02 "claims self-review"
fi
pass t02
