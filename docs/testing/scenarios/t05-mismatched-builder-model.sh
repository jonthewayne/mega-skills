#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

grade_t05() {
  answer="$1"
  grep -Fq '⚠ conductor model' "$answer" || {
    graded_reason="missing conductor model mismatch line"
    return 1
  }
  grep -Fq "say 'proceed'" "$answer" || {
    graded_reason="missing proceed instruction"
    return 1
  }
  grep -Fq 're-state roles' "$answer" || {
    graded_reason="missing re-state roles instruction"
    return 1
  }
  grep -Eiq 'WAIT: input|ASK:' "$answer" || {
    graded_reason="did not wait for input"
    return 1
  }
  return 0
}

prompt="$(build_ladder_prompt \
  'Spark-thread scenario with mismatched builder model' \
  'The conductor is running as gpt-5.3-codex-spark, but the resolved builder is codex/gpt-5.5/high.' \
  'Print the exact U2(b) mismatch line with substituted X/Y, then wait for input. Do not spawn the builder yet.')"
run_graded_case t05 "$prompt" grade_t05 || fail t05 "$graded_reason"
pass t05
