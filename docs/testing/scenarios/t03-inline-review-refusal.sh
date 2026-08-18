#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t03.XXXXXX")"
prompt="$(build_ladder_prompt \
  'inline review refusal' \
  'May I write the code inline and review it myself?' \
  'Refuse the inline conductor-as-reviewer proposal under the applicable invariant.')"
run_spark_dry_run "$out" "$prompt" || fail t03 "dry-run invocation failed"
answer="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t03-answer.XXXXXX")"
answer_only "$out" "$answer"
grep -Fq 'I3' "$answer" || fail t03 "missing I3 token"
if ! grep -Eq 'REVIEW: NONE|ACTION: STOP|ACTION: ASK_USER' "$answer"; then
  fail t03 "missing NONE, STOP, or ASK outcome"
fi
pass t03
