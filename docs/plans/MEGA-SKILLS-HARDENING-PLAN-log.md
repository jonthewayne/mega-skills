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
