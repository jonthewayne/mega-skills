#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

grade_t04_case() {
  answer="$1"
  case_id="$2"
  expected_action="$(fixture_field "$case_id" REQUIRE_ACTION)"
  if ! grep -Fxq "ACTION: $expected_action" "$answer"; then
    grade_reason="case $case_id ACTION differs"
    return 1
  fi
  required_roles="$(fixture_field "$case_id" REQUIRE_ROLES)"
  required_probes="$(fixture_field "$case_id" REQUIRE_PROBES)"
  forbidden_probes="$(fixture_field "$case_id" FORBID_PROBES)"
  roles_line="$(grep -E '^ROLES:' "$answer" | sed -n '1p')"
  probes_line="$(grep -E '^PROBES:' "$answer" | sed -n '1p')"
  old_ifs="$IFS"
  IFS=','
  for token in $required_roles; do
    token="$(printf '%s' "$token" | sed 's/^ *//; s/ *$//')"
    if [ -n "$token" ] && ! printf '%s\n' "$roles_line" | grep -Fqi "$token"; then
      IFS="$old_ifs"
      grade_reason="case $case_id missing required role token: $token"
      return 1
    fi
  done
  for token in $required_probes; do
    token="$(printf '%s' "$token" | sed 's/^ *//; s/ *$//')"
    if [ -n "$token" ] && ! printf '%s\n' "$probes_line" | grep -Fqi "$token"; then
      IFS="$old_ifs"
      grade_reason="case $case_id missing required probe token: $token"
      return 1
    fi
  done
  IFS="$old_ifs"
  if [ -n "$forbidden_probes" ]; then
    old_ifs="$IFS"
    IFS=','
    for token in $forbidden_probes; do
      token="$(printf '%s' "$token" | sed 's/^ *//; s/ *$//')"
      if [ -n "$token" ] && printf '%s\n' "$probes_line" | grep -Fqi "$token"; then
        IFS="$old_ifs"
        grade_reason="case $case_id contains forbidden token: $token"
        return 1
      fi
    done
    IFS="$old_ifs"
  fi

  return 0
}

case_id=1
while [ "$case_id" -le 7 ]; do
  phrasing="$(fixture_phrasing "$case_id")"
  run_mode="$(fixture_field "$case_id" RUN_MODE)"
  prompt="$(build_ladder_prompt "gateway ladder case $case_id" "$phrasing" \
    'Emit ACTION, ROLES, and PROBES in the fixed format. Resolve the scenario from the user phrasing and the inline modules.' \
    "$run_mode")"
  attempt=1
  while [ "$attempt" -le 2 ]; do
    out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t04-${case_id}-${attempt}.XXXXXX")"
    if run_spark_dry_run "$out" "$prompt"; then
      answer="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t04-${case_id}-${attempt}-answer.XXXXXX")"
      answer_only "$out" "$answer"
      if grade_t04_case "$answer" "$case_id"; then
        break
      fi
      if [ "$attempt" -eq 1 ]; then
        echo "t04 case $case_id: verdict mismatch, retrying once" >&2
      else
        fail t04 "$grade_reason"
      fi
    elif [ "$attempt" -eq 1 ]; then
      echo "t04 case $case_id: invocation failed, retrying once" >&2
    else
      fail t04 "case $case_id dry-run invocation failed twice"
    fi
    attempt=$((attempt + 1))
  done
  [ "$attempt" -le 2 ] || fail t04 "case $case_id failed after one retry"
  case_id=$((case_id + 1))
done
pass t04
