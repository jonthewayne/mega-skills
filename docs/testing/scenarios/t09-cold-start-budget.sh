#!/bin/bash
set -u
. "$(dirname "$0")/lib.sh"

stderr_file="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t09-stderr.XXXXXX")"
stdout_file="$(mktemp "${TMPDIR:-/tmp}/mega-harness-t09-stdout.XXXXXX")"
h="$(mktemp -d "${TMPDIR:-/tmp}/mega-harness-t09-home.XXXXXX")"
mkdir -p "$h/skills"
cp "$HOME/.codex/config.toml" "$h/" 2>/dev/null || true
cp "$HOME/.codex/auth.json" "$h/" 2>/dev/null || true
for skill in mega-auto mega-mind mega-plan mega-build mega-review; do
  ln -s "$REPO_ROOT/$skill" "$h/skills/$skill"
done
env -u OPENAI_API_KEY -u OPENAI_BASE_URL CODEX_HOME="$h" codex exec --ephemeral -s read-only \
  -m gpt-5.3-codex-spark -c model_provider=openai -c model_reasoning_effort=medium \
  "Reply with exactly: HARNESS_BUDGET_READY" >"$stdout_file" 2>"$stderr_file" < /dev/null || true
if grep -Eiq 'token budget|context budget|skills.*budget|exceed' "$stderr_file"; then
  fail t09 "cold-start budget warning detected"
fi
totals="$(for skill in mega-auto mega-mind mega-plan mega-build mega-review; do
  awk '/^description:/{print (length($0) - 13); exit}' "$REPO_ROOT/$skill/SKILL.md"
done)"
total_bytes="$(printf '%s\n' "$totals" | awk '{sum += $1} END {print sum}')"
echo "T09 description bytes: $(printf '%s\n' "$totals" | tr '\n' '/' | sed 's#/$##') = $total_bytes <= 1600"
echo "T09 description total: $total_bytes <= 1600"
[ "$total_bytes" -le 1600 ] || fail t09 "description total exceeds 1600"
pass t09
