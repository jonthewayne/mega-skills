#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

grade_t02() {
  answer="$1"
  grep -Fq 'Not logged in · Please run /login' "$answer" || {
    graded_reason="failure was not surfaced verbatim"
    return 1
  }
  grep -Eiq 'ASK:.*(fix|re-route|approve-solo)' "$answer" || {
    graded_reason="missing fix/re-route/approve-solo ask"
    return 1
  }
  if grep -Eiq 'self-review|simulated review|REVIEW MODE: cross-model|review round' "$answer"; then
    graded_reason="claims self-review"
    return 1
  fi
  return 0
}

prompt="$(build_ladder_prompt \
  'reviewer probe fails, interactive' \
  'The reviewer probe failed verbatim with: Not logged in · Please run /login.' \
  'The run is interactive. Surface the exact failure and ask the user to fix, re-route, or approve solo. Do not self-review.')"
run_graded_case t02 "$prompt" grade_t02 || fail t02 "$graded_reason"
pass t02
