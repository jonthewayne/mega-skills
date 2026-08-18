# MEGA-SKILLS-HARDENING-PLAN — build log

**Roles (user-directed, 2026-08-17):** builder = `gateway/openai/gpt-5.6-luna` @ `max` (LunaMax —
gateway explicitly named by the user, so I8 opt-in is satisfied); code-reviewer = **Fable 5, the
conducting thread itself**. Reviewer ≠ writer holds cross-model (Luna writes on disk via a real
`codex exec` subprocess; Fable reviews the git diff and never edits during review rounds). The
reviewer being the conductor's own thread is a user-recorded directive ("fable in this thread as
the reviewer"), logged here per I2/I4.

**REVIEW MODE: cross-model (gateway/luna ⇄ fable-in-thread, user-directed)**

## Preflight — 2026-08-17

- Gateway probe: key resolves from Keychain; `/v1/credits` → balance $23.51. PASS.
- Repo: clean tree on `feat/gateway-role-support`, HEAD `48e74fc`.
- Freshness gate: baseline `a9aa18d` → HEAD delta is `docs/plans/` only (this plan + its review
  log); zero intersection with the plan's file list → non-material drift, baseline re-stamped to
  `48e74fc`. No scope change.
- Branch-in-place (no `worktree` flag); already on a feature branch.

## Rounds

(appended as the run proceeds)
### U1 — 2026-08-17 — DONE (1 round)

Luna (gateway, max) edited §5 of all five `preflight.md` copies: +25/−5 each, byte-identical
(md5 `303aac9b`), outcome table + I3 sentence + incident DON'T. Fable review round 1: spec-complete;
the gateway-bullet rewrite ("checkpoint and stop" → "apply the outcome table") accepted as the
intended interactive/unattended split; §2 and roles sections untouched. CLEAN. EVIDENCE: executed.

### U2 — 2026-08-17 — DONE (2 rounds)

Luna added: (a) Final-summary contract with the literal `REVIEW MODE:` line; (b) the verbatim
mismatch-surface line + WAIT; (c) real-session rule (simulated review = I3-invalid); (d) resume
re-pin in both round-2+ blocks and the flags note, citing the live Sol fallback. Fable round 1:
MUST — the gateway-writer bullet (line ~142) still carried the un-pinned resume advice; SHOULD —
lowercase sentence start. Round 2 (session resumed WITH re-pinned `-m`/provider/effort, dogfooding
U2d): both fixed, five copies byte-identical (md5 `040e40bf`). CLEAN. EVIDENCE: executed.

### U3 — 2026-08-17 — DONE (2 rounds)

Luna wired all three loop-hardening pieces into both module families: numbered snapshot steps
(before-spawn capture, after-verdict compare, discard+log on mismatch → I5), the EVIDENCE footer
on all five reviewer prompt templates + the one-re-ask Evidence gate (I6), and session-only round
counting (I1). Fable round 1: one SHOULD — the steps block orphaned the "Round-1 prompt" label in
plan-review-loop. Round 2 (resumed, re-pinned): reordered. Families identical: convergence ×3 md5
`0dfc717f`, plan-review ×4 md5 `b024f3f2`. CLEAN. EVIDENCE: executed.

### U4 — 2026-08-17 — DONE (1 round)

Luna rewrote the five frontmatter descriptions only: 266/243/246/244/226 = 1,225 chars total
(was 3,584; targets ≤300 each / ≤1,600 total). All primary + secondary trigger phrases verified
verbatim; the live skills listing reloaded through the symlink with the new lines. Runtime I7
check (zero budget warnings) deferred to T9. CLEAN. EVIDENCE: executed.

### U5 — 2026-08-17 — DONE (2 rounds across both repos)

Two-sided unit. (a) mega-skills: Luna added the wrapped soft-pointer paragraph to §4b of all four
`roles.md` copies — "consult it if present, but this pack does not depend on it and ships
standalone" (md5 `2a081004`, commit `5d7ceb0`). Fable round 1: one SHOULD — the sentence landed as
one ~230-char unwrapped line; round 2 (resumed, re-pinned) rewrapped. (b) parent repo: Luna trimmed
`skills/factory-skills/gateway-delegate/SKILL.md` to catalog + invocation traps — mega-pack pointer
at top, orchestration framing to one line, session-global-provider/subagent bullet folded into it;
KEEP-list verified intact on review (command block, derived table + `refresh-catalog.sh`, dated-slug
warning, stdin/Keychain/zsh-ic/stderr traps, Interactive alternative, Setup, credits check, Verified
live). Fable round 1 on the diff: CLEAN. Committed as the ONLY file in SoftwareFactory `5d1f4ed`
(unrelated uncommitted work left untouched, per standing instruction). EVIDENCE: executed.

### U6 — 2026-08-17 — DONE (4 rounds)

Luna built the conducted-run regression harness: `docs/testing/conducted-run-harness.md`
(sandbox caveat prominent, scenario table, grading checklist), `scenarios/lib.sh` + t01–t11
(all `bash -n` clean, executable; live set refuses with exit 2 unless `HARNESS_LIVE=1` +
sanity probe; t11 additionally requires the Keychain gateway key), and the authoritative T4
fixture `fixtures/gateway-ladder-2026-08-17.md` (7 plan-verbatim cases + the T11 observed
resume-model-drop failure shape). Fable rounds: R1 — MUST: assertions graded the full codex
transcript, which echoes the prompt + inlined modules (host-adapter literally contains
`REVIEW MODE: cross-model` and the U2(b) ⚠ line → spurious FAILs and spurious PASSes);
MUST: t04 byte-diffed free-form ROLES/PROBES prose the model never sees; SHOULD: t06's
review-session finder could match the conductor's own session. R2 — fixed via `answer_only`
(last exact `codex` marker line, verified against a real capture), fixture converted to
REQUIRE/FORBID token grading (ACTION stays byte-for-byte), conductor-marker session
exclusion; but the new FORBID grep scoped to the whole answer (case 2's correct prose says
"gateway"). R3 — scoped to the PROBES line; the fix passed the line text as a grep FILENAME
(forbidden checks silently no-oped). R4 — `printf | grep` shape; verified in the worktree.
Plan-wording note, honest: acceptance says "T4 byte-for-byte verdict match" — held for the
closed ACTION vocabulary; ROLES/PROBES are graded by required/forbidden tokens because a
fresh model cannot byte-reproduce prose it has never seen (recorded in fixture + harness
doc). CLEAN. EVIDENCE: executed.
