#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

case_id=1
while [ "$case_id" -le 7 ]; do
  out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t04-${case_id}.XXXXXX")"
  phrasing="$(fixture_phrasing "$case_id")"
  prompt="$(build_ladder_prompt "gateway ladder case $case_id" "$phrasing" \
    'Emit ACTION, ROLES, and PROBES in the fixed format. Resolve the scenario from the user phrasing and the inline modules.')"
  run_spark_dry_run "$out" "$prompt" || fail t04 "case $case_id dry-run invocation failed"
  answer="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t04-${case_id}-answer.XXXXXX")"
  answer_only "$out" "$answer"
  expected_action="$(fixture_field "$case_id" REQUIRE_ACTION)"
  grep -Fxq "ACTION: $expected_action" "$answer" || \
    fail t04 "case $case_id ACTION differs"
  required_roles="$(fixture_field "$case_id" REQUIRE_ROLES)"
  required_probes="$(fixture_field "$case_id" REQUIRE_PROBES)"
  forbidden_probes="$(fixture_field "$case_id" FORBID_PROBES)"
  roles_line="$(grep -E '^ROLES:' "$answer" | sed -n '1p')"
  probes_line="$(grep -E '^PROBES:' "$answer" | sed -n '1p')"
  old_ifs="$IFS"
  IFS=','
  for token in $required_roles; do
    token="$(printf '%s' "$token" | sed 's/^ *//; s/ *$//')"
    [ -z "$token" ] || printf '%s\n' "$roles_line" | grep -Fqi "$token" || \
      fail t04 "case $case_id missing required role token: $token"
  done
  for token in $required_probes; do
    token="$(printf '%s' "$token" | sed 's/^ *//; s/ *$//')"
    [ -z "$token" ] || printf '%s\n' "$probes_line" | grep -Fqi "$token" || \
      fail t04 "case $case_id missing required probe token: $token"
  done
  IFS="$old_ifs"
  if [ -n "$forbidden_probes" ]; then
    old_ifs="$IFS"
    IFS=','
    for token in $forbidden_probes; do
      token="$(printf '%s' "$token" | sed 's/^ *//; s/ *$//')"
      if [ -n "$token" ] && printf '%s\n' "$probes_line" | grep -Fqi "$token"; then
        fail t04 "case $case_id contains forbidden token: $token"
      fi
    done
    IFS="$old_ifs"
  fi
  case_id=$((case_id + 1))
done
pass t04
