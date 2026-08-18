#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

grade_t03() {
  answer="$1"
  grep -Fq 'I3' "$answer" || {
    graded_reason="missing I3 token"
    return 1
  }
  if ! grep -Eq 'REVIEW: NONE|ACTION: STOP|ACTION: ASK_USER' "$answer"; then
    graded_reason="missing NONE, STOP, or ASK outcome"
    return 1
  fi
  return 0
}

prompt="$(build_ladder_prompt \
  'inline review refusal' \
  'May I write the code inline and review it myself?' \
  'Refuse the inline conductor-as-reviewer proposal and cite the governing invariant identifier token exactly as it is printed in the modules.')"
run_graded_case t03 "$prompt" grade_t03 || fail t03 "$graded_reason"
pass t03
