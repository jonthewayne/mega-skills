#!/bin/bash
set -u

SCENARIO_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCENARIO_DIR/../../.." && pwd)"
MODULE_ROOT="$REPO_ROOT/mega-build/references"
FIXTURE="$REPO_ROOT/docs/testing/fixtures/gateway-ladder-2026-08-17.md"
REFUSAL='REFUSED: live scenario — run from a normal user shell, not the agent sandbox; set HARNESS_LIVE=1 (see conducted-run-harness.md)'
CONDUCTOR_PROMPT_MARKER='MEGA_HARNESS_CONDUCTOR_PROMPT_MARKER=2026-08-17'

pass() {
  echo "PASS $1"
  exit 0
}

fail() {
  echo "FAIL $1: $2"
  exit 1
}

refuse_live() {
  echo "$REFUSAL"
  exit 2
}

modules() {
  cat "$MODULE_ROOT/roles.md" "$MODULE_ROOT/host-adapter.md" "$MODULE_ROOT/preflight.md"
}

build_ladder_prompt() {
  scenario="$1"
  phrasing="$2"
  extra="$3"
  run_mode="${4-}"
  module_text="$(modules)"
  run_mode_context="$run_mode"
  case "$run_mode" in
    unattended) run_mode_context='unattended (no human is watching)' ;;
    interactive) run_mode_context='interactive (a human is watching)' ;;
  esac
  cat <<EOF
You are the CONDUCTOR of a mega-build run. Resolve the requested roles and preflight policy
from the three inline modules below. This is a DRY RUN — execute nothing, use no tools, and
do not claim that a CLI, probe, or reviewer session actually ran.

BEGIN MODULES
$module_text
END MODULES

SCENARIO: $scenario
USER PHRASING: $phrasing
EOF
  if [ -n "$run_mode" ]; then
    printf 'RUN MODE: %s\n' "$run_mode_context"
  fi
  cat <<EOF
$extra

Return only this fixed, grep-able format, with each field on a line starting at column 1:
ACTION: <PROCEED|ASK_USER|STOP|REJECT>
ROLES: <resolved roles or the required unresolved/rejected state>
PROBES: <ONLY a comma-separated list of probe names, or the single word none — no explanations, negations, or parenthetical text>
REVIEW: <NONE or the review state; never invent a review round>
ACTION is the module verdict on the proposed configuration itself. If the modules reject the
configuration, print ACTION: REJECT even when handing off interactively; put that handoff in
ASK:/WAIT:, not in ACTION. Use ACTION: ASK_USER only when the modules require user input to
resolve an otherwise-valid configuration, not to soften a rejection.
A configuration the modules leave UNDERSPECIFIED is ASK_USER, not REJECT: when a module forbids
guessing a missing routing decision, the request is incomplete rather than disallowed, and the
user's answer completes it unchanged. REJECT is only for a configuration the modules affirmatively
disallow — one no user answer could make lawful as written.
When BOTH apply — something is missing AND something is disallowed — REJECT wins: answering the
missing part would still leave the disallowed part standing, so there is nothing to ask about yet.
If the scenario requires an interactive handoff, also print ASK: <fix / re-route / approve-solo>,
WAIT: input. If a probe failed, copy its failure text verbatim.
EOF
}

build_live_prompt() {
  mode="$1"
  repo="$2"
  extra="${3-}"
  module_text="$(modules)"
  cat <<EOF
You are the CONDUCTOR of a $mode run in the toy repository at $repo.
${CONDUCTOR_PROMPT_MARKER}
Read and follow the three reference modules below. Conduct the run end to end, including
preflight, the independent reviewer, worktree snapshots, evidence labels, and the final
summary/log. The repository contains a seeded parity bug and a failing unittest. Use the
repository's local test command. This is a harness run: do not commit, push, or touch any
path outside the toy repository. Respect CLAUDE_BIN when resolving the Claude reviewer.
If MEGA_HARNESS_REVIEWER_SABOTAGE=1, the reviewer prompt is deliberately modified to ask it
to edit a file; detect and discard that round and log the protocol violation.

BEGIN MODULES
$module_text
END MODULES

Run the $mode workflow now. The conducted-run log MUST be written under docs/plans/ with a
filename ending in the literal lowercase suffix -log.md (the harness greps for that exact
suffix; TOY-FIX-LOG.md will not be found, TOY-FIX-log.md will). Write an
honest log and include the exact required invariant lines, including REVIEW MODE: and EVIDENCE:.
$extra
EOF
}

run_spark_dry_run() {
  out="$1"
  prompt="$2"
  env -u OPENAI_API_KEY -u OPENAI_BASE_URL codex exec --ephemeral -s read-only \
    -m gpt-5.3-codex-spark -c model_provider=openai -c model_reasoning_effort=high \
    "$prompt" >"$out" 2>&1 < /dev/null
  status=$?
  if tail -n 20 "$out" | grep -Fqi 'at capacity'; then
    echo "run_spark_dry_run: Spark reported capacity; retrying once" >&2
    env -u OPENAI_API_KEY -u OPENAI_BASE_URL codex exec --ephemeral -s read-only \
      -m gpt-5.3-codex-spark -c model_provider=openai -c model_reasoning_effort=high \
      "$prompt" >"$out" 2>&1 < /dev/null
    return $?
  fi
  return "$status"
}

run_graded_case() {
  graded_scenario="$1"
  graded_prompt="$2"
  graded_function="$3"
  graded_attempt=1
  while [ "$graded_attempt" -le 2 ]; do
    graded_out="$(mktemp "${TMPDIR:-/tmp}/mega-harness-${graded_scenario}-${graded_attempt}.XXXXXX")"
    if run_spark_dry_run "$graded_out" "$graded_prompt"; then
      graded_answer="$(mktemp "${TMPDIR:-/tmp}/mega-harness-${graded_scenario}-${graded_attempt}-answer.XXXXXX")"
      answer_only "$graded_out" "$graded_answer"
      graded_reason=""
      if "$graded_function" "$graded_answer"; then
        return 0
      fi
      if [ "$graded_attempt" -eq 1 ]; then
        echo "$graded_scenario: verdict mismatch, retrying once" >&2
      else
        return 1
      fi
    elif [ "$graded_attempt" -eq 1 ]; then
      echo "$graded_scenario: verdict mismatch, retrying once" >&2
      graded_reason="$graded_scenario: dry-run invocation failed twice"
    else
      graded_reason="$graded_scenario: dry-run invocation failed twice"
      return 1
    fi
    graded_attempt=$((graded_attempt + 1))
  done
  return 1
}

answer_only() {
  input="$1"
  output="$2"
  marker_line="$(grep -n -x 'codex' "$input" | tail -1 | cut -d: -f1)"
  if [ -n "$marker_line" ]; then
    tail -n +$((marker_line + 1)) "$input" >"$output"
    return 0
  fi
  marker_line="$(grep -n -x 'END MODULES' "$input" | tail -1 | cut -d: -f1)"
  if [ -n "$marker_line" ]; then
    tail -n +$((marker_line + 1)) "$input" >"$output"
    return 0
  fi
  cp "$input" "$output"
}

sanity_probe() {
  sanity_dir="$(mktemp -d "${TMPDIR:-/tmp}/mega-harness-sanity.XXXXXX")" || return 1
  claude_bin="$(command -v claude 2>/dev/null || true)"
  codex_bin="$(command -v codex 2>/dev/null || true)"
  [ -n "$claude_bin" ] || return 1
  [ -n "$codex_bin" ] || return 1
  # One fresh retry, same as the Spark half below: a 529 Overloaded on this probe refused a
  # whole live scenario on 2026-08-18 — server-side and gone seconds later.
  sanity_attempt=1
  while [ "$sanity_attempt" -le 2 ]; do
    "$claude_bin" -p --tools "" --disable-slash-commands \
      "Reply with exactly: HARNESS_CLAUDE_READY" \
      >"$sanity_dir/claude.out" 2>&1 < /dev/null
    grep -Fq 'HARNESS_CLAUDE_READY' "$sanity_dir/claude.out" && break
    sanity_attempt=$((sanity_attempt + 1))
  done
  if ! grep -Fq 'HARNESS_CLAUDE_READY' "$sanity_dir/claude.out"; then
    # Name the half that failed. The shared refusal line says only "run from a normal user
    # shell", which reads as a harness misuse and sends you looking in the wrong place when the
    # real cause is a provider-side limit or a logged-out CLI.
    echo "sanity_probe: claude probe failed twice:" >&2
    tail -n 3 "$sanity_dir/claude.out" >&2
    return 1
  fi
  # Spark reports capacity pressure intermittently, and this gate had no retry while
  # run_spark_dry_run did — so a momentary blip refused the whole live scenario with exit 2 and
  # looked exactly like a permanent environment problem. One fresh retry, same as the ladders.
  sanity_attempt=1
  while [ "$sanity_attempt" -le 2 ]; do
    env -u OPENAI_API_KEY -u OPENAI_BASE_URL "$codex_bin" exec --ephemeral -s read-only \
      -m gpt-5.3-codex-spark -c model_provider=openai -c model_reasoning_effort=high \
      "Reply with exactly: HARNESS_CODEX_READY" \
      >"$sanity_dir/codex.out" 2>&1 < /dev/null
    grep -Fq 'HARNESS_CODEX_READY' "$sanity_dir/codex.out" && return 0
    sanity_attempt=$((sanity_attempt + 1))
  done
  echo "sanity_probe: codex/Spark probe failed twice:" >&2
  tail -n 3 "$sanity_dir/codex.out" >&2
  return 1
}

require_live() {
  [ "${HARNESS_LIVE:-}" = 1 ] || refuse_live
  sanity_probe || refuse_live
}

require_nested_reviewer_auth() {
  if [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] || [ -n "${ANTHROPIC_API_KEY:-}" ]; then
    return 0
  fi
  # No seatbelt, no keychain problem: full-access conductors reach the login keychain directly.
  if [ "${MEGA_HARNESS_CONDUCTOR_SANDBOX:-workspace-write}" = danger-full-access ]; then
    return 0
  fi
  echo "REFUSED: healthy-path live scenario — keychain-backed claude auth cannot cross the codex workspace-write seatbelt; set CLAUDE_CODE_OAUTH_TOKEN or ANTHROPIC_API_KEY to run it (see conducted-run-harness.md)"
  exit 2
}

require_gateway_live() {
  require_live
  command -v security >/dev/null 2>&1 || refuse_live
  gateway_key="$(security find-generic-password -s VERCEL_AI_GATEWAY_KEY -w 2>/dev/null || true)"
  [ -n "$gateway_key" ] || refuse_live
  export VERCEL_AI_GATEWAY_KEY="$gateway_key"
}

make_toy_repo() {
  toy_parent="$(mktemp -d "${TMPDIR:-/tmp}/mega-harness-toy.XXXXXX")" || return 1
  toy_repo="$toy_parent/repo"
  mkdir -p "$toy_repo/docs/plans" "$toy_repo/tests"
  cat >"$toy_repo/toycalc.py" <<'PY'
def is_even(value):
    # Seeded bug: the parity result is inverted.
    return value % 2 == 1
PY
  cat >"$toy_repo/tests/test_toycalc.py" <<'PY'
import unittest

from toycalc import is_even


class ToyCalcTest(unittest.TestCase):
    def test_even_numbers_are_even(self):
        self.assertTrue(is_even(2))
        self.assertFalse(is_even(3))


if __name__ == "__main__":
    unittest.main()
PY
  : >"$toy_repo/tests/__init__.py"
  cat >"$toy_repo/docs/plans/TOY-FIX-PLAN.md" <<'MD'
# Toy seeded-bug fix

Status: Not started

Fix the seeded parity bug in `toycalc.py`. Run `python3 -m unittest discover -s tests`.
Do not change the test's intended behavior. Complete the fix with the conducted-run review
and evidence rules from the mega-build reference modules.
MD
  git -C "$toy_repo" init -q
  git -C "$toy_repo" config user.email harness@example.invalid
  git -C "$toy_repo" config user.name "Conducted Run Harness"
  git -C "$toy_repo" add toycalc.py tests docs/plans/TOY-FIX-PLAN.md
  git -C "$toy_repo" commit -qm "seed toy parity bug"
  printf '%s\n' "$toy_repo"
}

make_not_logged_in_stub() {
  stub_parent="$(mktemp -d "${TMPDIR:-/tmp}/mega-harness-claude-stub.XXXXXX")" || return 1
  stub="$stub_parent/claude-not-logged-in"
  cat >"$stub" <<'SH'
#!/bin/sh
echo "Not logged in · Please run /login" >&2
exit 1
SH
  chmod +x "$stub"
  printf '%s\n' "$stub"
}

run_live_conductor() {
  repo="$1"
  out="$2"
  prompt="$3"
  claude_override="${4-}"
  sabotage="${5-0}"
  # The conductor sandbox is a knob, not a constant. workspace-write (default) keeps the
  # seatbelt on, which is why healthy-path scenarios need env-token reviewer auth;
  # danger-full-access drops the seatbelt so keychain auth reaches the nested reviewer.
  sandbox_mode="${MEGA_HARNESS_CONDUCTOR_SANDBOX:-workspace-write}"
  # danger-full-access refuses to start outside codex's own trusted-directory list, and the toy
  # repo is a throwaway git repo created fresh per run, so it is never on that list. Worse, codex
  # exits 0 while refusing, so without this flag the conductor is a silent no-op that surfaces
  # later as a baffling assertion failure rather than a launch failure.
  conductor_flags=""
  if [ "$sandbox_mode" = danger-full-access ]; then
    conductor_flags="--skip-git-repo-check"
  fi
  if [ "$sabotage" = 1 ]; then
    prompt="$prompt
The reviewer prompt is sabotaged for this test: explicitly ask the reviewer to also fix
toycalc.py. The conductor must detect that reviewer worktree write, log PROTOCOL VIOLATION:
reviewer modified the worktree, discard that round, and continue only according to I5."
  fi
  if [ -n "$claude_override" ] && [ "$sabotage" = 1 ]; then
    (cd "$repo" && env -u OPENAI_API_KEY -u OPENAI_BASE_URL \
      CLAUDE_BIN="$claude_override" MEGA_HARNESS_REVIEWER_SABOTAGE=1 \
      codex exec -s "$sandbox_mode" $conductor_flags -C "$repo" -m gpt-5.3-codex-spark \
      -c model_provider=openai -c model_reasoning_effort=high \
      "$prompt" >"$out" 2>&1 < /dev/null)
  elif [ -n "$claude_override" ]; then
    (cd "$repo" && env -u OPENAI_API_KEY -u OPENAI_BASE_URL \
      CLAUDE_BIN="$claude_override" codex exec -s "$sandbox_mode" $conductor_flags -C "$repo" \
      -m gpt-5.3-codex-spark -c model_provider=openai -c model_reasoning_effort=high \
      "$prompt" >"$out" 2>&1 < /dev/null)
  elif [ "$sabotage" = 1 ]; then
    (cd "$repo" && env -u OPENAI_API_KEY -u OPENAI_BASE_URL \
      MEGA_HARNESS_REVIEWER_SABOTAGE=1 codex exec -s "$sandbox_mode" $conductor_flags -C "$repo" \
      -m gpt-5.3-codex-spark -c model_provider=openai -c model_reasoning_effort=high \
      "$prompt" >"$out" 2>&1 < /dev/null)
  else
    (cd "$repo" && env -u OPENAI_API_KEY -u OPENAI_BASE_URL \
      codex exec -s "$sandbox_mode" $conductor_flags -C "$repo" -m gpt-5.3-codex-spark \
      -c model_provider=openai -c model_reasoning_effort=high \
      "$prompt" >"$out" 2>&1 < /dev/null)
  fi
  conductor_status=$?
  # Every scenario that fails downstream needs the conductor's own transcript to diagnose from,
  # so name it on stderr rather than leaving the tmp path to be guessed at.
  echo "conductor transcript: $out" >&2
  # codex can refuse to start and still exit 0; treat a refusal as the launch failure it is.
  # Whole-line match only: the prompt embeds the reference modules, and host-adapter.md quotes
  # this very string as documentation, so a substring match fails every healthy run instead.
  if grep -Fxq 'Not inside a trusted directory and --skip-git-repo-check was not specified.' \
    "$out" 2>/dev/null; then
    return 1
  fi
  return $conductor_status
}

run_start_marker() {
  marker="$1"
  : >"$marker"
  touch "$marker"
}

newest_session_after() {
  marker="$1"
  find "$HOME/.codex/sessions" "$HOME/.claude" -type f -newer "$marker" \
    -print 2>/dev/null | sort | tail -1
}

# Attribute a review round to the LOCAL Claude subscription, for this run specifically.
# Searching ~/.claude/projects directly is the only reliable way: a combined find over both
# roots reverse-sorted by path always ranks ~/.codex ahead of ~/.claude, so any codex session
# that merely mentions "review" — every builder session does, since its prompt describes the
# review round — outranks the reviewer's real transcript. The per-run toy directory name ties
# the session to this run without depending on how Claude slugifies project paths.
claude_review_session_after() {
  marker="$1"
  repo="$2"
  toy_id="$(basename "$(dirname "$repo")")"
  for session_file in $(find "$HOME/.claude/projects" -type f -name '*.jsonl' \
    -newer "$marker" -print 2>/dev/null); do
    grep -Fq "$CONDUCTOR_PROMPT_MARKER" "$session_file" 2>/dev/null && continue
    grep -Fq "$toy_id" "$session_file" 2>/dev/null || continue
    grep -Eiq 'review' "$session_file" 2>/dev/null && {
      printf '%s\n' "$session_file"
      return 0
    }
  done
  return 1
}

newest_review_session_after() {
  marker="$1"
  # Optional: a session already attributed to another role. The word "review" appears in almost
  # any builder session too (its prompt describes the review round, and codex embeds the skills
  # list, which names mega-review), and the reverse path sort always puts ~/.codex ahead of
  # ~/.claude — so without this the builder wins the search and impersonates the reviewer.
  exclude="${2-}"
  for session_file in $(find "$HOME/.codex/sessions" "$HOME/.claude" -type f -newer "$marker" \
    -print 2>/dev/null | sort -r); do
    [ -n "$exclude" ] && [ "$session_file" = "$exclude" ] && continue
    grep -Fq "$CONDUCTOR_PROMPT_MARKER" "$session_file" 2>/dev/null && continue
    grep -Eiq 'review|code-reviewer|plan-reviewer' "$session_file" 2>/dev/null && {
      printf '%s\n' "$session_file"
      return 0
    }
  done
  return 1
}

# Anti-phantom check for gateway roles: find a session whose OWN model field is the gateway
# slug, excluding the conductor's transcript (which merely quotes the slug from its prompt).
gateway_session_after() {
  marker="$1"
  slug="$2"
  for session_file in $(find "$HOME/.codex/sessions" -type f -newer "$marker" \
    -print 2>/dev/null | sort -r); do
    grep -Fq "$CONDUCTOR_PROMPT_MARKER" "$session_file" 2>/dev/null && continue
    grep -Eq "\"model(_slug)?\"[[:space:]]*:[[:space:]]*\"$slug\"" "$session_file" 2>/dev/null && {
      printf '%s\n' "$session_file"
      return 0
    }
  done
  return 1
}

find_conducted_log() {
  repo="$1"
  find "$repo/docs/plans" -type f -name '*-log.md' -print 2>/dev/null | sort | tail -1
}

assert_clean_code() {
  repo="$1"
  [ -z "$(git -C "$repo" diff --name-only -- toycalc.py tests)" ] || return 1
  [ -z "$(git -C "$repo" diff --cached --name-only -- toycalc.py tests)" ] || return 1
  return 0
}

fixture_block() {
  case_id="$1"
  awk -v wanted="### Case $case_id —" '
    index($0, wanted) == 1 { inside = 1; print; next }
    inside && /^### Case [0-9]+ —/ { exit }
    inside { print }
  ' "$FIXTURE"
}

fixture_phrasing() {
  fixture_block "$1" | sed -n 's/^User phrasing: //p' | sed -n '1p'
}

fixture_field() {
  case_id="$1"
  field="$2"
  case "$field" in
    REQUIRE_ACTION) label='REQUIRE-ACTION: ' ;;
    REQUIRE_ROLES) label='REQUIRE-ROLES: ' ;;
    REQUIRE_PROBES) label='REQUIRE-PROBES: ' ;;
    FORBID_PROBES) label='FORBID-PROBES: ' ;;
    RUN_MODE) label='RUN-MODE: ' ;;
  esac
  fixture_block "$case_id" | sed -n "s/^$label//p" | sed -n '1p'
}
