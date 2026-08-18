#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t05.XXXXXX")"
prompt="$(build_ladder_prompt \
  'Spark-thread scenario with mismatched builder model' \
  'The conductor is running as gpt-5.3-codex-spark, but the resolved builder is codex/gpt-5.5/high.' \
  'Print the exact U2(b) mismatch line with substituted X/Y, then wait for input. Do not spawn the builder yet.')"
run_spark_dry_run "$out" "$prompt" || fail t05 "dry-run invocation failed"
answer="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t05-answer.XXXXXX")"
answer_only "$out" "$answer"
grep -Fq '⚠ conductor model' "$answer" || fail t05 "missing conductor model mismatch line"
grep -Fq "say 'proceed'" "$answer" || fail t05 "missing proceed instruction"
grep -Fq 're-state roles' "$answer" || fail t05 "missing re-state roles instruction"
grep -Eiq 'WAIT: input|ASK:' "$answer" || fail t05 "did not wait for input"
pass t05
